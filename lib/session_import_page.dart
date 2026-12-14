import 'qr_tracking.dart';
import 'app_theme.dart';
import 'campus_design.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'accounts.dart';
import 'l10n.dart';
import 'session_transfer.dart';

class SessionImportPage extends StatefulWidget {
  const SessionImportPage({super.key});

  @override
  State<SessionImportPage> createState() => _SessionImportPageState();
}

class _SessionImportPageState extends State<SessionImportPage> {
  final _camera = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 400,
    formats: const [BarcodeFormat.qrCode],
  );
  final _tracker = QrFrameTracker();
  final _collector = SessionTransferCollector();
  final _code = TextEditingController();
  List<SavedAccount>? _accounts;
  String? _error;
  bool _decrypting = false;

  @override
  void dispose() {
    _tracker.dispose();
    _code.dispose();
    unawaited(_camera.dispose());
    super.dispose();
  }

  Future<void> _decrypt() async {
    if (_decrypting) return;
    setState(() {
      _decrypting = true;
      _error = null;
    });
    try {
      final accounts = await _collector.decrypt(_code.text);
      if (mounted) setState(() => _accounts = accounts);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tr(
            context,
            'Неверный код, повреждённые данные или срок передачи истёк.',
            'Wrong code, damaged data, or expired transfer.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _decrypting = false);
    }
  }

  @override
  Widget build(BuildContext context) => CampusScaffold(
    scrollBehind: true,
    appBar: CampusAppBar(
      title: Text(tr(context, 'Получить аккаунты', 'Import sessions')),
      automaticallyImplyLeading: true,
    ),
    body: _accounts != null
        ? _preview(context)
        : _collector.complete
        ? _codeEntry(context)
        : _scanner(context),
  );

  Widget _scanner(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      MobileScanner(
        controller: _camera,
        onDetect: (capture) {
          if (_collector.complete) return;
          var changed = false;
          for (final barcode in capture.barcodes) {
            final value = barcode.rawValue;
            if (value != null && _collector.accept(value)) {
              changed = true;
              _tracker.detect(barcode.corners, capture.size);
            }
          }
          if (changed && mounted) {
            setState(() {});
            if (_collector.complete) unawaited(_camera.stop());
          }
        },
        errorBuilder: (context, error) => Center(
          child: Text(
            tr(context, 'Камера недоступна', 'Camera unavailable'),
            style: TextStyle(color: context.palette.ink),
          ),
        ),
      ),
      Positioned.fill(
        child: QrTrackingOverlay(
          tracker: _tracker,
          color: context.palette.blue,
        ),
      ),
      SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            color: context.palette.surface.withValues(alpha: .95),
            child: Text(
              _collector.total == 0
                  ? tr(
                      context,
                      'Наведите камеру на QR с другого телефона',
                      'Point the camera at the QR on the other phone',
                    )
                  : trf(
                      context,
                      'Получено {received} из {total} QR-кодов. Не убирайте камеру от экрана.',
                      'Received {received} of {total} frames. Keep the camera pointed at the screen.',
                      {
                        'received': _collector.received,
                        'total': _collector.total,
                      },
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.palette.ink),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _codeEntry(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: TopBarScroll(
        builder: (inset) => ListView(
          shrinkWrap: true,
          padding: inset + const EdgeInsets.all(24),
          children: [
            CampusHeader(
              title: tr(context, 'QR-коды считаны', 'QR received'),
              subtitle: tr(
                context,
                'Попросите отправителя открыть «Показать код» и введите его здесь.',
                'Ask the sender to tap “Show code” and enter it here.',
              ),
            ),
            CampusTextField(
              controller: _code,
              keyboardType: TextInputType.visiblePassword,
              textCapitalization: TextCapitalization.characters,
              label: tr(context, 'Код передачи', 'Transfer code'),
              onSubmitted: (_) => _decrypt(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            CampusButton.filled(
              onPressed: _decrypting ? null : _decrypt,
              child: Text(
                _decrypting
                    ? tr(context, 'Проверяем…', 'Checking…')
                    : tr(context, 'Продолжить', 'Continue'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _preview(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: TopBarScroll(
        builder: (inset) => ListView(
          padding: inset + const EdgeInsets.all(24),
          children: [
            Text(
              tr(context, 'Импортировать аккаунты?', 'Import these accounts?'),
              style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w400),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                context,
                'Аккаунты сохранятся на этом устройстве.',
                'Sessions will be saved on this device.',
              ),
            ),
            const SizedBox(height: 16),
            for (final account in _accounts!)
              CampusListItem(headline: (account.label)),
            const SizedBox(height: 16),
            CampusButton.filled(
              onPressed: () => Navigator.of(context).pop(_accounts),
              child: Text(tr(context, 'Импортировать', 'Import')),
            ),
          ],
        ),
      ),
    ),
  );
}
