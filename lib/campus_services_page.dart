import 'lk_page.dart';
import 'academic_group_page.dart';
import 'semester_coursework.dart';
import 'university_directory_page.dart';
import 'pulse_login_qr_page.dart';
import 'frontend/campus_glyphs.dart';
import 'pulse_inbox_page.dart';
import 'study_language_page.dart';
import 'schedule_changes_page.dart';

import 'package:material_ui/material_ui.dart';

import 'academic_page.dart';
import 'equipment_page.dart';
import 'campus_design.dart';
import 'campus_maps_page.dart';
import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';
import 'frontend/settings_view.dart';
import 'l10n.dart';
import 'schedule_compare_page.dart';
import 'server_api.dart';
import 'server_profile_page.dart';

class CampusServicesPage extends StatefulWidget {
  const CampusServicesPage({
    super.key,
    this.openToday,
    this.server,
    this.openSchedule,
    this.openPasses,
    this.session,
    this.onSession,
  });
  final VoidCallback? openToday, openSchedule, openPasses;
  final String? session;
  final ValueChanged<String?>? onSession;
  final AaServerApi? server;

  @override
  State<CampusServicesPage> createState() => _ServicesState();
}

class _ServicesState extends State<CampusServicesPage> {
  String? _cookie;
  void _sessionChanged(String? cookie) {
    if (mounted) {
      setState(() => _cookie = cookie);
      widget.onSession?.call(cookie);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cookie = widget.onSession == null ? _cookie : widget.session;
    Widget row(
      Glyph icon,
      String name,
      VoidCallback action, {
      bool last = false,
    }) => CampusListItem(
      headline: name,
      leading: GlyphIcon(icon, size: 22),
      navigation: true,
      showDivider: !last,
      onTap: action,
    );

    void push(Widget page) =>
        Navigator.of(context)
            .push<void>(MaterialPageRoute(builder: (_) => page));

    return SettingsView(
      embedded: true,
      sections: [
        SettingsSection(tr(context, 'Учёба и кампус', 'Study and campus'), [
          if (widget.openSchedule case final action?)
            row(AppGlyphs.logs, tr(context, 'Расписание', 'Schedule'), action),
          row(
            AppGlyphs.sync,
            tr(context, 'Изменения расписания', 'Schedule changes'),
            () => push(
              ScheduleChangesPage(
                server: widget.server?.client,
                session: cookie,
                onSession: _sessionChanged,
              ),
            ),
          ),
          if (widget.openPasses case final action?)
            row(AppGlyphs.account, tr(context, 'Пропуска', 'Passes'), action),
          row(
            AppGlyphs.logs,
            tr(context, 'Оценки и учебный план', 'Grades and study plan'),
            () => push(
              AcademicPage(
                server: widget.server?.client,
                session: cookie,
                onSession: _sessionChanged,
              ),
            ),
          ),
          row(
            journalGlyph,
            tr(context, 'Посещаемость по предметам', 'Course attendance'),
            () => push(
              AcademicPage(
                attendance: true,
                server: widget.server?.client,
                session: cookie,
                onSession: _sessionChanged,
              ),
            ),
          ),
          row(
            AppGlyphs.devices,
            tr(context, 'Бронирование оборудования', 'Equipment booking'),
            () => push(
              EquipmentPage(
                server: widget.server?.client,
                session: cookie,
                onSession: _sessionChanged,
              ),
            ),
          ),
          if (widget.openToday case final action?)
            row(AppGlyphs.dashboard, tr(context, 'Сегодня', 'Today'), action),
          row(
            AppGlyphs.split,
            tr(context, 'Сравнить расписания', 'Compare schedules'),
            () => push(ScheduleComparePage(server: widget.server)),
          ),
          row(
            AppGlyphs.pin,
            tr(context, 'Карты кампусов', 'Campus maps'),
            () => push(const CampusMapsPage()),
            last: true,
          ),
        ]),
        SettingsSection('РТУ МИРЭА', [
          row(
            AppGlyphs.listAdd,
            tr(context, 'Задания СДО', 'Coursework'),
            () => push(
              SemesterCourseworkPage(
                server: widget.server?.client,
                session: cookie,
                onSession: _sessionChanged,
              ),
            ),
          ),
          row(
            AppGlyphs.account,
            tr(context, 'Личный кабинет', 'Student portal'),
            () => push(const LkPage()),
          ),
          row(
            AppGlyphs.resources,
            tr(context, 'Дистанционное обучение', 'Online education'),
            () => push(const UniversityDirectoryPage()),
          ),
          row(
            AppGlyphs.profiles,
            tr(context, 'Справочник студента', 'Student handbook'),
            () => push(const UniversityDirectoryPage(handbook: true)),
            last: true,
          ),
        ]),
        SettingsSection('Pulse', [
          row(
            AppGlyphs.qrCode,
            tr(context, 'Подтвердить вход по QR', 'Approve sign-in by QR'),
            () => push(const PulseLoginQrPage()),
          ),
          row(
            AppGlyphs.profiles,
            tr(context, 'Учебная группа', 'Academic group'),
            () => push(
              AcademicGroupPage(
                server: widget.server?.client,
                session: cookie,
                onSession: _sessionChanged,
              ),
            ),
          ),
          row(
            AppGlyphs.language,
            tr(context, 'Иностранный язык', 'Foreign language'),
            () => push(
              StudyLanguagePage(
                server: widget.server?.client,
                session: cookie,
                onSession: _sessionChanged,
              ),
            ),
          ),
          for (final forms in [false, true])
            row(
              forms ? AppGlyphs.compose : inboxGlyph,
              forms
                  ? tr(context, 'Заявления МФЦ', 'MFC applications')
                  : tr(context, 'Уведомления Пульса', 'Pulse inbox'),
              () => push(
                PulseInboxPage(
                  forms: forms,
                  session: cookie,
                  server: widget.server?.client,
                  onSession: _sessionChanged,
                ),
              ),
              last: forms && cookie == null,
            ),
          if (cookie != null)
            row(
              AppGlyphs.lock,
              tr(
                context,
                'Отключить Пульс в сервисах',
                'Disconnect Pulse from Services',
              ),
              () => _sessionChanged(null),
              last: true,
            ),
        ]),
        if (widget.server case final api?)
          SettingsSection('AA ID', [
            row(
              AppGlyphs.account,
              tr(context, 'Мой профиль', 'My profile'),
              () => push(ServerProfilePage(api: api)),
              last: true,
            ),
          ]),
      ],
    );
  }
}
