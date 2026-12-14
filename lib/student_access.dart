import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'aa_id.dart';
import 'accounts.dart';
import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'l10n.dart';
import 'pulse_api.dart';
import 'pulse_login.dart';
import 'server_login_page.dart';

/// The ordinary path always uses the AA ID grant. A missing operation on an
/// older server must never be treated as evidence that the user's login expired.
class StudentAccess {
  StudentAccess({
    required this.linked,
    required String? session,
    required this.onSession,
  }) : cookie = session ?? (linked ? PulseApi.linkedSession : null);
  final bool linked;
  final ValueChanged<String?> onSession;
  String? cookie;
  bool unsupported = false;
  bool reconnect = false;
  String? _expiredGrant;
  bool get needsAction => unsupported || cookie == null;
  bool handle(Object error) {
    if (error is! PulseApiException) return false;
    if (error.unsupportedService) {
      unsupported = true;
      cookie = null;
      return true;
    }
    if (!error.sessionExpired) return false;
    final wasLinked = cookie == PulseApi.linkedSession;
    cookie = null;
    reconnect = wasLinked;
    _expiredGrant = AaId.session?.sessionId;
    if (!wasLinked) onSession(null);
    return true;
  }

  Future<void> retryLinked(Future<void> Function() reload) async {
    if (!linked || !reconnect) return;
    cookie = PulseApi.linkedSession;
    reconnect = false;
    await reload();
  }

  Future<void> connect(
    BuildContext context,
    Future<void> Function() reload, {
    bool local = false,
  }) async {
    if (local || !linked) {
      final account = await Navigator.of(context).push<SavedAccount>(
        MaterialPageRoute(builder: (_) => const PulseLoginPage()),
      );
      if (!context.mounted || account == null) return;
      cookie = account.cookie;
      onSession(cookie);
    } else {
      if (reconnect && _expiredGrant == AaId.session?.sessionId) {
        final previous = AaId.session;
        if (previous == null) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ServerLoginPage(
              address: AaId.url,
              expectedUserId: previous.userId,
            ),
          ),
        );
        final next = AaId.session;
        if (!context.mounted ||
            next == null ||
            !next.linked ||
            next.userId != previous.userId ||
            next.sessionId == previous.sessionId) {
          return;
        }
      }
      cookie = PulseApi.linkedSession;
    }
    unsupported = false;
    reconnect = false;
    if (context.mounted) await reload();
  }
}

class StudentAccessCard extends StatelessWidget {
  const StudentAccessCard({
    super.key,
    required this.access,
    required this.reload,
    this.introduction,
  });
  final StudentAccess access;
  final Future<void> Function() reload;
  final String? introduction;
  @override
  Widget build(BuildContext context) {
    final message = access.unsupported
        ? tr(
            context,
            'Для входа через AA ID обновите сервер сессий.',
            'The session server needs an update to support AA ID here.',
          )
        : access.reconnect
        ? tr(
            context,
            'Сессия МИРЭА истекла. Подключите аккаунт снова для всех сервисов.',
            'Your MIREA session expired. Reconnect once for all services.',
          )
        : access.cookie == null
        ? introduction
        : tr(
            context,
            'Не удалось загрузить данные.',
            'Could not load records.',
          );
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message != null) ...[Text(message), const SizedBox(height: 14)],
          CampusButton.filled(
            onPressed: () =>
                access.needsAction ? access.connect(context, reload) : reload(),
            child: Text(
              access.reconnect
                  ? tr(context, 'Подключить МИРЭА', 'Reconnect MIREA')
                  : access.cookie == null && !access.linked
                  ? tr(context, 'Войти в Пульс', 'Sign in to Pulse')
                  : tr(context, 'Повторить', 'Retry'),
            ),
          ),
          if (access.reconnect)
            CampusButton.text(
              onPressed: () => access.retryLinked(reload),
              child: Text(tr(context, 'Повторить', 'Retry')),
            ),
          if (access.unsupported)
            CampusButton.text(
              onPressed: () => access.connect(context, reload, local: true),
              child: Text(tr(context, 'Войти в Пульс', 'Sign in to Pulse')),
            ),
        ],
      ),
    );
  }
}

/// Fast replies need no extra text. On a longer check, explain that the
/// session server can renew access without asking for another sign-in.
class StudentServiceProgress extends StatefulWidget {
  const StudentServiceProgress({super.key});
  @override
  State<StudentServiceProgress> createState() => _ServiceProgressState();
}

class _ServiceProgressState extends State<StudentServiceProgress> {
  Timer? timer;
  bool waiting = false;
  @override
  void initState() {
    super.initState();
    timer = Timer(
      const Duration(seconds: 4),
      () => setState(() => waiting = true),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const CampusProgress.linear(),
      if (waiting)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Semantics(
            liveRegion: true,
            child: Text(
              tr(
                context,
                'Пульс отвечает дольше обычного. Повторный вход пока не нужен.',
                'Pulse is taking longer than usual. No need to sign in again yet.',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
    ],
  );
}
