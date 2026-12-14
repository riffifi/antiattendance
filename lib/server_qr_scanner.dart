import 'app_haptics.dart';

import 'package:antiattendance/frontend/typography.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/flclashx/button.dart';
import 'frontend/flclashx/chip.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/flclashx/navigation_dock.dart' show ElasticPress;
import 'frontend/flclashx/shape.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'pulse_api.dart';
import 'qr_tracking.dart';
import 'server_api.dart';
import 'server_scan_queue.dart';
import 'server_workspace.dart' show ServerMessage, serverError;

class ServerQrScanner extends StatefulWidget {
  const ServerQrScanner({
    super.key,
    required this.api,
    required this.people,
    required this.lessonStart,
  });
  final AaServerApi api;
  final List<Map<String, dynamic>> people;
  final int lessonStart;
  @override
  State<ServerQrScanner> createState() => _ServerQrScannerState();
}

class _ServerQrScannerState extends State<ServerQrScanner>
    with WidgetsBindingObserver {
  final _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 400,
  );
  final _tracker = QrFrameTracker();
  late final _queue = ServerScanQueue(
    api: widget.api,
    people: widget.people,
    lessonStart: widget.lessonStart,
  );
  String? _hint;
  int _confirmed = 0;
  bool _blocked = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _confirmed = _queue.confirmed;
    _queue.addListener(_updated);
  }

  void _updated() {
    if (!mounted) return;
    if (_queue.blocked && !_blocked) {
      AppHaptics.selection();
    } else if (_queue.confirmed > _confirmed) {
      AppHaptics.selection();
    }
    _confirmed = _queue.confirmed;
    _blocked = _queue.blocked;
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _queue.paused = state != AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _queue.removeListener(_updated);
    _queue.dispose();
    _tracker.dispose();
    unawaited(_camera.dispose());
    super.dispose();
  }

  void _close() =>
      Navigator.of(context)
          .pop(Map<String, Map<String, dynamic>>.from(_queue.results));
  String _personStatus(Map<String, dynamic> person) {
    final result = _queue.results[person['id']];
    final message = result?['message'];
    if (message is String && message.trim().isNotEmpty) {
      return trMessage(context, message);
    }
    if (result?['state'] == 'approved') {
      return tr(context, 'Отметка подтверждена', 'Attendance confirmed');
    }
    return _queue.processing
        ? tr(context, 'Подождите…', 'Please wait…')
        : tr(context, 'В очереди', 'Queued');
  }

  void _detect(BarcodeCapture capture) {
    for (final code in capture.barcodes) {
      final raw = code.rawValue;
      if (raw == null) continue;
      try {
        attendanceTokenFromQr(raw);
      } on FormatException {
        if (_hint == null) {
          setState(
            () => _hint = tr(
              context,
              'Нужен QR-код посещаемости.',
              'Scan an attendance QR code.',
            ),
          );
        }
        continue;
      }
      if (_hint != null) setState(() => _hint = null);
      _tracker.detect(code.corners, capture.size);
      unawaited(_queue.accept(raw));
      break;
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _camera.toggleTorch();
    } catch (_) {
      // The camera can stop between reading its state and tapping the control.
    }
  }

  @override
  Widget build(BuildContext context) {
    final gutter = AaPageLayout.gutter(context);
    return PopScope(
      canPop: !_queue.processing,
      child: CampusScaffold(
        appBar: CampusAppBar(
          title: Text(tr(context, 'Сканировать QR', 'Scan QR')),
          leading: CampusTextAction(
            icon: Icons.close_rounded,
            label: tr(context, 'Закрыть', 'Close'),
            onPressed: _queue.processing ? null : _close,
          ),
          actions: [
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: _camera,
              builder: (context, state, _) {
                final enabled =
                    state.isRunning &&
                    state.torchState != TorchState.unavailable;
                return ElasticPress(
                  enabled: enabled,
                  child: TonalButtonTheme(
                    size: TonalButtonSize.docked,
                    child: IconButton(
                      isSelected: state.torchState == TorchState.on,
                      icon: const GlyphIcon(AppGlyphs.bolt),
                      selectedIcon: GlyphIcon(
                        AppGlyphs.bolt,
                        fill: 1,
                        color: context.appearance.accentText,
                      ),
                      tooltip: tr(context, 'Фонарик', 'Flashlight'),
                      onPressed: enabled ? _toggleTorch : null,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, bounds) => Padding(
            padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Expanded(
                  child: ClipRSuperellipse(
                    borderRadius: AppRadius.xl,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        MobileScanner(
                          controller: _camera,
                          fit: BoxFit.cover,
                          onDetect: _detect,
                          errorBuilder: (context, _) => ColoredBox(
                            color: context.appearance.surface,
                            child: Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GlyphIcon(
                                      AppGlyphs.qrCode,
                                      size: 32,
                                      color: context.appearance.secondary,
                                    ),
                                    const SizedBox(height: 12),
                                    AaText(
                                      tr(
                                        context,
                                        'Камера недоступна. Проверьте разрешение на использование камеры.',
                                        'Camera unavailable. Check your camera permission.',
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        QrTrackingOverlay(
                          tracker: _tracker,
                          color: _queue.remaining == 0
                              ? Theme.of(context).colorScheme.primary
                              : Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: bounds.maxHeight * .42,
                  ),
                  child: DashboardCard(
                    radius: AppRadius.xl,
                    padding: EdgeInsets.zero,
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Semantics(
                            liveRegion: true,
                            child: CommonChip(
                              label: _queue.remaining == 0
                                  ? tr(context, 'Все отмечены', 'All confirmed')
                                  : trf(
                                      context,
                                      'Осталось {remaining} из {total}',
                                      '{remaining} of {total} remaining',
                                      {
                                        'remaining': _queue.remaining,
                                        'total': widget.people.length,
                                      },
                                    ),
                            ),
                          ),
                        ),
                        if (_queue.processing) ...[
                          const SizedBox(height: 8),
                          const CampusProgress.linear(),
                        ],
                        if (_queue.checkingResults)
                          AaText(
                            tr(
                              context,
                              'Проверяем отметки…',
                              'Checking attendance…',
                            ),
                            role: AaType.caption,
                            color: context.appearance.secondary,
                          ),
                        if (_hint != null)
                          ServerMessage(message: _hint!, isError: false),
                        if (_queue.error != null)
                          ServerMessage(
                            message: _queue.error is FormatException
                                ? tr(
                                    context,
                                    'Ответ не подтверждён. Проверьте результаты перед повторной попыткой.',
                                    'The result is uncertain. Check attendance before retrying.',
                                  )
                                : serverError(context, _queue.error!),
                          ),
                        if (_queue.blocked && _queue.canRetry)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TonalButton(
                              size: TonalButtonSize.docked,
                              glyph: AppGlyphs.refresh,
                              onPressed: _queue.processing
                                  ? null
                                  : _queue.retry,
                              label: tr(context, 'Повторить', 'Retry'),
                            ),
                          ),
                        for (final (index, person) in widget.people.indexed)
                          CampusListItem(
                            leading: GlyphIcon(
                              _queue.results[person['id']]?['state'] ==
                                      'approved'
                                  ? AppGlyphs.checkCircle
                                  : AppGlyphs.clock,
                              size: 20,
                              color:
                                  _queue.results[person['id']]?['state'] ==
                                      'approved'
                                  ? context.appearance.accentText
                                  : context.appearance.secondary,
                            ),
                            headline:
                                '${person['label'] ?? person['username'] ?? '—'}',
                            supportingText: _personStatus(person),
                            showDivider: index < widget.people.length - 1,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
