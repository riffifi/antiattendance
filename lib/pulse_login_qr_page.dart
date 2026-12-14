import 'dart:async';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'campus_design.dart';
import 'l10n.dart';
import 'login_qr.dart';

class PulseLoginQrPage extends StatefulWidget {
  const PulseLoginQrPage({super.key});

  @override
  State<PulseLoginQrPage> createState() => _PulseLoginQrPageState();
}

class _PulseLoginQrPageState extends State<PulseLoginQrPage> {
  final _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 500,
  );
  String? _qr;
  String? _hint;
  String? _pageError;
  bool _authorizing = false;
  bool _loading = false;

  @override
  void dispose() {
    unawaited(_camera.dispose());
    super.dispose();
  }

  void _detect(BarcodeCapture capture) {
    if (_qr != null) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;
      final link = mireaLoginQr(raw);
      if (link == null) {
        if (_hint == null) {
          setState(
            () => _hint = tr(
              context,
              'Нужен QR-код входа МИРЭА, не код посещаемости.',
              'Scan a MIREA sign-in QR, not an attendance code.',
            ),
          );
        }
        continue;
      }
      setState(() {
        _qr = link;
        _hint = null;
      });
      unawaited(_camera.stop());
      return;
    }
  }

  Future<void> _authorize() async {
    if (_qr == null || _authorizing) return;
    setState(() {
      _authorizing = true;
      _loading = true;
      _pageError = null;
    });
  }

  Future<void> _scanAgain() async {
    setState(() {
      _qr = null;
      _hint = null;
      _pageError = null;
      _authorizing = false;
      _loading = false;
    });
    await _camera.start();
  }

  Future<void> _toggleTorch() async {
    try {
      await _camera.toggleTorch();
    } catch (_) {
      // The camera may stop while the control is being tapped.
    }
  }

  Widget _cameraView(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, space) {
          final size = (space.maxWidth - 48)
              .clamp(0.0, 340.0)
              .clamp(0.0, space.maxHeight * .61);
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: space.maxHeight),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Text(
                          tr(
                            context,
                            'Наведите камеру на QR-код входа МИРЭА на другом устройстве.',
                            'Point the camera at the MIREA sign-in QR on the other device.',
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        width: size,
                        height: size,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          border: Border.all(width: 2, color: colors.primary),
                          borderRadius: BorderRadius.circular(32),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(26),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              MobileScanner(
                                controller: _camera,
                                onDetect: _detect,
                                errorBuilder: (context, error) {
                                  return ColoredBox(
                                    color: colors.surfaceContainerHighest,
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Text(
                                          tr(
                                            context,
                                            'Камера недоступна. Проверьте разрешение на её использование.',
                                            'Camera unavailable. Check that camera access is allowed.',
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (_hint != null)
                        Semantics(
                          liveRegion: true,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _hint!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                        ),
                      ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _camera,
                        builder: (context, state, _) {
                          final on = state.torchState == TorchState.on;
                          return Semantics(
                            toggled: on,
                            child: CampusButton.text(
                              onPressed:
                                  state.isRunning &&
                                      state.torchState != TorchState.unavailable
                                  ? _toggleTorch
                                  : null,
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Icon(
                                    on
                                        ? Icons.flashlight_off_rounded
                                        : Icons.flashlight_on_rounded,
                                  ),
                                  Text(tr(context, 'Фонарик', 'Flashlight')),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _review(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: colors.primaryContainer,
                child: Icon(
                  Icons.devices_rounded,
                  size: 36,
                  color: colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                Uri.parse(_qr!).host,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: colors.primary),
              ),
              const SizedBox(height: 16),
              Text(
                tr(context, 'QR-код входа МИРЭА', 'MIREA sign-in QR'),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  context,
                  'Продолжайте только если вы сами начали вход на другом устройстве. Для подтверждения используется активная сессия МИРЭА в приложении. Посещение не отправляется, новый аккаунт не добавляется.',
                  'Continue only if you started signing in on the other device. Approval uses the active MIREA session in this app. No attendance is submitted and no account is added.',
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  context,
                  'Если МИРЭА попросит войти, отмените действие и сначала войдите в Pulse на этом телефоне.',
                  'If MIREA asks you to sign in, cancel and sign in to Pulse on this phone first.',
                ),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (_pageError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _pageError!,
                    style: TextStyle(color: colors.error),
                    textAlign: TextAlign.center,
                  ),
                ),
              if (_loading) ...[
                const CampusProgress.linear(),
                const SizedBox(height: 12),
              ],
              SizedBox(
                width: double.infinity,
                child: CampusButton.filled(
                  onPressed: _authorizing ? null : _authorize,
                  child: Text(
                    tr(context, 'Подтвердить вход', 'Approve sign-in'),
                  ),
                ),
              ),
              CampusButton.text(
                onPressed: _scanAgain,
                child: Text(
                  tr(context, 'Сканировать другой код', 'Scan another code'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _authorizationView(BuildContext context) {
    final qr = _qr;
    if (qr == null) return const SizedBox.shrink();
    return Stack(
      children: [
        Positioned.fill(
          child: InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(qr)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              supportZoom: true,
            ),
            shouldOverrideUrlLoading: (controller, action) async {
              final uri = Uri.tryParse(action.request.url?.toString() ?? '');
              final trusted =
                  uri != null &&
                  uri.scheme == 'https' &&
                  !uri.hasPort &&
                  uri.userInfo.isEmpty &&
                  {'sso.mirea.ru', 'pulse.mirea.ru'}.contains(uri.host);
              if (trusted) return NavigationActionPolicy.ALLOW;
              if (mounted) {
                setState(() {
                  _pageError = tr(
                    context,
                    'Переход на недоверенный адрес заблокирован.',
                    'Navigation to an untrusted address was blocked.',
                  );
                  _loading = false;
                });
              }
              return NavigationActionPolicy.CANCEL;
            },
            onLoadStart: (controller, url) {
              if (mounted) setState(() => _loading = true);
            },
            onLoadStop: (controller, url) {
              if (mounted) setState(() => _loading = false);
            },
            onReceivedError: (controller, request, error) {
              if (request.isForMainFrame == true && mounted) {
                setState(() {
                  _pageError = tr(
                    context,
                    'Не удалось открыть страницу подтверждения МИРЭА.',
                    'Could not open the MIREA approval page.',
                  );
                  _loading = false;
                });
              }
            },
          ),
        ),
        if (_loading)
          const Align(
            alignment: Alignment.topCenter,
            child: CampusProgress.linear(),
          ),
        if (_pageError != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _pageError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final supported = Platform.isAndroid || Platform.isIOS;
    return CampusScaffold(
      appBar: CampusAppBar(
        title: Text(
          tr(context, 'Подтвердить вход по QR', 'Approve sign-in by QR'),
        ),
        actions: [
          if (_authorizing)
            IconButton(
              tooltip: tr(
                context,
                'Сканировать другой код',
                'Scan another code',
              ),
              onPressed: _scanAgain,
              icon: const Icon(Icons.qr_code_scanner_rounded),
            ),
        ],
      ),
      body: !supported
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  tr(
                    context,
                    'Сканирование QR доступно на Android и iOS.',
                    'QR scanning is available on Android and iOS.',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : _authorizing
          ? _authorizationView(context)
          : _qr != null
          ? _review(context)
          : _cameraView(context),
    );
  }
}
