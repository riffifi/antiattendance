import 'alert_models.dart';
import 'translations.dart';

class AppAlertCopy {
  const AppAlertCopy(this.language);
  final String language;
  String text(String english, String russian) {
    if (language == 'ru') return russian;
    final value = translations[english];
    return switch (language) {
      'fr' => value?.$1 ?? english,
      'pt' => value?.$2 ?? english,
      'zh' => value?.$3 ?? english,
      _ => english,
    };
  }

  Map<String, String> get channels => {
    'requests': text('Pass requests', 'Запросы пропусков'),
    'classes': text('Class reminders', 'Напоминания о занятиях'),
    'signIn': text('Sign-in reminders', 'Напоминания о входе'),
    'signInTitle': text('Sign-in needed', 'Нужно войти снова'),
    'signInBody': text(
      'Open AA to reconnect your account.',
      'Откройте AA, чтобы войти снова.',
    ),
  };
  String title(AppAlertDraft alert) => switch (alert.kind) {
    AppAlertKind.passRequest => text(
      'New pass request',
      'Новый запрос пропуска',
    ),
    AppAlertKind.passGranted => text('Pass access granted', 'Пропуск доступен'),
    AppAlertKind.passRevoked => text(
      'Pass access changed',
      'Доступ к пропуску изменён',
    ),
    AppAlertKind.requestUpdated => text(
      'Pass request updated',
      'Запрос пропуска обновлён',
    ),
    AppAlertKind.classReminder => text('Next class', 'Следующее занятие'),
    AppAlertKind.signIn => channels['signInTitle']!,
  };
  String body(AppAlertDraft alert) {
    final name = alert.details['name'] ?? '';
    return switch (alert.kind) {
      AppAlertKind.passRequest =>
        name.isEmpty
            ? text(
                'Someone requested access to your pass. Open AA to review.',
                'Кто-то запросил ваш пропуск. Откройте AA, чтобы проверить.',
              )
            : text(
                '{name} requested access to your pass.',
                '{name} запросил доступ к вашему пропуску.',
              ).replaceAll('{name}', name),
      AppAlertKind.passGranted =>
        name.isEmpty
            ? text(
                'A shared pass is now available in AA.',
                'В AA доступен новый общий пропуск.',
              )
            : text(
                '{name} shared a pass with you.',
                '{name} поделился с вами пропуском.',
              ).replaceAll('{name}', name),
      AppAlertKind.passRevoked => text(
        'A shared pass is no longer available. Open AA to check.',
        'Общий пропуск больше недоступен. Откройте AA, чтобы проверить.',
      ),
      AppAlertKind.requestUpdated => text(
        'Your pass request changed. Open AA for the latest status.',
        'Ваш запрос пропуска изменился. Актуальный статус — в AA.',
      ),
      AppAlertKind.signIn => channels['signInBody']!,
      AppAlertKind.classReminder => [
        if ('${alert.details['subject'] ?? ''}'.isNotEmpty)
          alert.details['subject']!,
        if (int.tryParse(alert.details['start'] ?? '') case final int start)
          _time(
            DateTime.fromMillisecondsSinceEpoch(
              start,
              isUtc: true,
            ).add(const Duration(hours: 3)),
          ),
        if ('${alert.details['room'] ?? ''}'.isNotEmpty) alert.details['room']!,
      ].join(' · '),
    };
  }

  String _time(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  Map<String, Object> render(AppAlertDraft alert) => {
    ...alert.toJson(),
    'title': title(alert),
    'body': body(alert),
    'destination': alert.destination,
    'channel':
        channels[alert.kind == AppAlertKind.classReminder
            ? 'classes'
            : alert.kind == AppAlertKind.signIn
            ? 'signIn'
            : 'requests']!,
  };
}
