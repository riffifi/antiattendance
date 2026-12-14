import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'aa_id.dart';
import 'campus_design.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'nfc_pass.dart';
import 'server_api.dart';
import 'server_sessions.dart';

abstract final class QuickPass {
  static const _storage = FlutterSecureStorage();
  static const _key = 'quick_pass_selection';
  static int _generation = 0;
  static Future<void> clear() async {
    ++_generation;
    if (!Platform.isAndroid) return;
    try {
      await nfcPassChannel.invokeMethod<void>('quickClear');
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  static Future<String?> selected() => _storage.read(key: _key);

  static Future<void> choose(String? id) async {
    await clear();
    if (id == null) {
      await _storage.delete(key: _key);
    } else {
      await _storage.write(key: _key, value: id);
    }
  }

  static Future<bool> sync(
    AaServerApi api, {
    List<Map<String, dynamic>>? available,
  }) async {
    final owner = AaId.session?.userId;
    if (owner == null || !Platform.isAndroid) {
      return false;
    }
    final generation = ++_generation;
    try {
      final choice = await selected();
      if (choice == 'off' || generation != _generation) return false;
      final cards =
          available ?? serverRows((await api.digitalPasses())['passes']);
      if (generation != _generation) return false;
      final card = cards
          .where(
            (item) => choice == null
                ? item['own'] == true
                : item['account_id'] == choice,
          )
          .firstOrNull;
      if (card == null || card['pass_allowed'] != true) {
        await clear();
        return false;
      }
      final id = card['account_id'] as String;
      final pass = await api.digitalPass(id);
      if (generation != _generation || owner != AaId.session?.userId) {
        return false;
      }
      final number = pass['number'];
      if (pass['account_id'] != id ||
          number is! String ||
          (int.tryParse(number) ?? 0) <= 0) {
        await clear();
        return false;
      }
      final lifetime = card['own'] == true
          ? const Duration(hours: 24)
          : const Duration(seconds: 90);
      var until = DateTime.now().add(lifetime);
      final expiry = pass['expires_at'];
      if (expiry != null) {
        final end = expiry is num
            ? DateTime.fromMillisecondsSinceEpoch(
                (expiry * (expiry < 1e12 ? 1000 : 1)).round(),
              )
            : DateTime.tryParse('$expiry');
        if (end == null || !end.isAfter(DateTime.now())) {
          await clear();
          return false;
        }
        if (end.isBefore(until)) until = end;
      }
      await nfcPassChannel.invokeMethod<void>('quickSave', {
        'number': number,
        'until': until.millisecondsSinceEpoch,
      });
      return true;
    } catch (error) {
      if (generation == _generation &&
          error is SessionServerException &&
          [401, 403, 404].contains(error.status)) {
        await clear();
      }
      return false;
    }
  }
}

class QuickPassPage extends StatefulWidget {
  const QuickPassPage({super.key, required this.api});
  final AaServerApi api;
  @override
  State<QuickPassPage> createState() => _QuickPassPageState();
}

class _QuickPassPageState extends State<QuickPassPage> {
  List<Map<String, dynamic>> _shared = [];
  String? _selected;
  bool _busy = true, _ready = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _selected = await QuickPass.selected();
      _ready = await nfcPassChannel.invokeMethod<bool>('quickReady') ?? false;
      _shared = serverRows((await widget.api.digitalPasses())['passes'])
          .where((p) => p['own'] == false && p['pass_allowed'] == true)
          .toList();
    } catch (_) {
      // Keep the device's offline status available without connectivity.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(String? value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await QuickPass.choose(value);
      _selected = value;
      _ready = await QuickPass.sync(widget.api);
    } catch (_) {
      _ready = false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget option(String? id, String title) => CampusListItem(
      headline: title,
      selected: _selected == id,
      trailing: _selected == id ? const Icon(Icons.check_rounded) : null,
      onTap: _busy ? null : () => _choose(id),
    );
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(tr(context, 'Быстрый проход', 'Quick scan')),
      ),
      body: CampusPageBody(
        child: TopBarScroll(
          builder: (inset) => ListView(
            padding: inset + AaPageLayout.insets(context),
            children: [
              if (_busy) const CampusProgress.compact(),
              option(null, tr(context, 'Мой пропуск', 'My pass')),
              for (final pass in _shared)
                option(
                  pass['account_id'] as String,
                  '${pass['label'] ?? pass['username']}',
                ),
              option('off', tr(context, 'Выключено', 'Off')),
              if (!_busy && _selected != 'off') ...[
                const SizedBox(height: 16),
                Text(
                  _ready
                      ? tr(
                          context,
                          'Пропуск готов. Разблокируйте телефон и приложите к считывателю.',
                          'Pass ready. Unlock your phone and hold it near the reader.',
                        )
                      : tr(
                          context,
                          'Пропуск недоступен. Подключитесь к сети и выберите пропуск снова.',
                          'Pass unavailable. Reconnect and select the pass again.',
                        ),
                ),
                const SizedBox(height: 12),
                Text(
                  tr(
                    context,
                    'Без сети: свой пропуск до 24 часов, общий до 90 секунд после проверки.',
                    'Offline after verification: your pass lasts up to 24 hours, shared passes up to 90 seconds.',
                  ),
                ),
                const SizedBox(height: 16),
                CampusButton.filled(
                  onPressed: () async {
                    try {
                      await nfcPassChannel.invokeMethod<void>('quickOverlay');
                    } on PlatformException {
                      if (context.mounted) {
                        CampusNotice.show(
                          context,
                          message: tr(
                            context,
                            'Не удалось открыть настройки.',
                            'Could not open settings.',
                          ),
                        );
                      }
                    }
                  },
                  child: Text(
                    tr(
                      context,
                      'Разрешить показ поверх приложений',
                      'Allow feedback over other apps',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
