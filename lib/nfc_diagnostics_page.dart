import 'package:antiattendance/frontend/typography.dart';

import 'campus_design.dart';

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'l10n.dart';

class NfcDiagnosticsPage extends StatefulWidget {
  const NfcDiagnosticsPage({super.key});

  @override
  State<NfcDiagnosticsPage> createState() => _NfcDiagnosticsPageState();
}

class _NfcDiagnosticsPageState extends State<NfcDiagnosticsPage> {
  static const _channel = MethodChannel('antiattendance/nfc_diagnostics');

  String? _errorCode;
  Map<String, Object?>? _tag;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler(_handleNativeCall);
      WidgetsBinding.instance.addPostFrameCallback((_) => _start());
    }
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method != 'tagDetected' || !mounted) return;
    final raw = call.arguments;
    if (raw is! Map) return;
    setState(() {
      _tag = raw.map((key, value) => MapEntry('$key', value));
      _errorCode = null;
    });
  }

  Future<void> _start() async {
    if (!mounted) return;
    try {
      await _channel.invokeMethod<void>('start');
      if (mounted) setState(() => _scanning = true);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _errorCode = error.code);
    } catch (_) {
      if (mounted) setState(() => _errorCode = 'NFC_ERROR');
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler(null);
      unawaited(_channel.invokeMethod<void>('stop').catchError((_) {}));
    }
    super.dispose();
  }

  String _status(BuildContext context) {
    if (!Platform.isAndroid) {
      return tr(
        context,
        'Доступно только на Android.',
        'Available on Android only.',
      );
    }
    return switch (_errorCode) {
      'NFC_UNAVAILABLE' => tr(
        context,
        'На этом телефоне нет NFC.',
        'This phone has no NFC reader.',
      ),
      'NFC_DISABLED' => tr(
        context,
        'Включите NFC в настройках телефона и откройте экран снова.',
        'Turn on NFC in phone settings, then reopen this screen.',
      ),
      null when _tag != null => tr(
        context,
        'Устройство NFC обнаружено.',
        'NFC device detected.',
      ),
      null when _scanning => tr(
        context,
        'Поднесите телефон с открытым пропуском к задней панели этого телефона.',
        'Hold the phone with its pass open against the back of this phone.',
      ),
      null => tr(context, 'Запускаем NFC…', 'Starting NFC…'),
      _ => tr(context, 'Не удалось запустить NFC.', 'Could not start NFC.'),
    };
  }

  Widget _detail(String label, Object? value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Text(label, style: TextStyle(color: context.palette.muted)),
        ),
        Expanded(
          flex: 4,
          child: SelectableText('$value', textAlign: TextAlign.end),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tag = _tag;
    final technologies = (tag?['technologies'] as List?)?.join(', ') ?? '—';
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Проверка NFC', 'NFC diagnostics')),
        automaticallyImplyLeading: true,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: TopBarScroll(
              builder: (inset) => ListView(
                padding: inset + const EdgeInsets.fromLTRB(24, 32, 24, 48),
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.zero,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AaText(
                          _status(context),
                          role: AaType.heading,
                          weight: 400,
                        ),
                        if (_scanning && tag == null) ...[
                          const SizedBox(height: 16),
                          const CampusProgress.linear(),
                        ],
                      ],
                    ),
                  ),
                  if (tag != null) ...[
                    const SizedBox(height: 20),
                    CampusSectionTitle(
                      tr(
                        context,
                        'Что увидел телефон',
                        'What this phone detected',
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.zero,
                      ),
                      child: Column(
                        children: [
                          _detail(
                            tr(context, 'Технологии', 'Technologies'),
                            technologies,
                          ),
                          if (tag['atqa'] != null)
                            _detail('NFC-A ATQA', tag['atqa']),
                          if (tag['sak'] != null)
                            _detail('NFC-A SAK', tag['sak']),
                          if (tag['maxTransceiveLength'] != null) ...[
                            _detail(
                              tr(
                                context,
                                'ISO-DEP: максимальный размер',
                                'ISO-DEP max bytes',
                              ),
                              tag['maxTransceiveLength'],
                            ),
                            _detail(
                              tr(
                                context,
                                'ISO-DEP: исторические байты',
                                'ISO-DEP historical bytes',
                              ),
                              tag['historicalBytesLength'],
                            ),
                            _detail(
                              tr(
                                context,
                                'ISO-DEP: байты верхнего уровня',
                                'ISO-DEP higher layer bytes',
                              ),
                              tag['hiLayerResponseLength'],
                            ),
                            _detail(
                              tr(context, 'Расширенные APDU', 'Extended APDU'),
                              tag['extendedApduSupported'] == true
                                  ? tr(context, 'Да', 'Yes')
                                  : tr(context, 'Нет', 'No'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    tr(
                      context,
                      'Это технические сведения о NFC-соединении. Они не подтверждают, что обнаружен именно Пульс; данные пропуска не считываются и не сохраняются.',
                      'These are NFC connection details. They do not confirm that the device is Pulse; pass data is neither read nor saved.',
                    ),
                    style: TextStyle(
                      color: context.palette.muted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
