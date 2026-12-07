import 'dart:async';

import 'aa_id.dart';
import 'alert_copy.dart';
import 'alert_sync.dart';
import 'alerts_platform.dart';
import 'server_api.dart';
import 'server_sessions.dart';

/// Foreground checks complement Android's periodic worker. Neither an event
/// burst nor repeated resumes starts overlapping snapshots.
class AppAlertCoordinator {
  AppAlertCoordinator({required this.language});
  final String Function() language;
  final AppAlertsPlatform _platform = const NativeAppAlertsPlatform();
  StreamSubscription<void>? _accounts, _server;
  Timer? _timer, _debounce;
  bool _disposed = false, _foreground = true;
  Future<void>? _running;

  void start() {
    _accounts = AaId.changes.listen((_) => request());
    _server = ServerSessions.changes.listen((_) => request());
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => request());
    request();
  }

  void resume(bool foreground) {
    _foreground = foreground;
    if (foreground) request();
  }

  void request() {
    if (_disposed || !_foreground || _debounce?.isActive == true) return;
    _debounce = Timer(const Duration(seconds: 2), () {
      if (!_disposed && _foreground) {
        _running ??= _sync().whenComplete(() => _running = null);
      }
    });
  }

  Future<void> _sync() async {
    try {
      await AaId.initialize();
      await ServerSessions.initialize();
      final server = ServerSessions.active, session = AaId.session;
      if (_disposed || server == null || session == null) return;
      final provider = AaId.url;
      bool current() =>
          !_disposed &&
          identical(server, ServerSessions.active) &&
          session.userId == AaId.session?.userId &&
          provider == AaId.url;
      final scope = alertAccountScope(
        server.base.origin,
        provider,
        session.userId,
      );
      final state = await _platform.state(scope);
      if (!current() || !state.preferences.enabled) return;
      final copy = AppAlertCopy(language());
      if (state.scope != scope) {
        if (!await _platform.configure(scope, state, state.preferences, copy) ||
            !current()) {
          return;
        }
      }
      await AppAlertSync(
        api: AaServerApi(server),
        platform: _platform,
        scope: scope,
        isCurrent: current,
        copy: copy,
      ).sync();
    } catch (_) {
      // A background refresh never blocks navigation; the next check retries.
    }
  }

  void dispose() {
    _disposed = true;
    _accounts?.cancel();
    _server?.cancel();
    _timer?.cancel();
    _debounce?.cancel();
  }
}
