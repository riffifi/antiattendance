import 'package:material_ui/material_ui.dart';

import 'student_access.dart';
import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'frontend/material_controls.dart';
import 'frontend/page_layout.dart';
import 'l10n.dart';
import 'pulse_api.dart';
import 'server_sessions.dart';

class EquipmentPage extends StatefulWidget {
  const EquipmentPage({
    super.key,
    this.server,
    required this.session,
    required this.onSession,
  });
  final SessionServerClient? server;
  final String? session;
  final ValueChanged<String?> onSession;
  @override
  State<EquipmentPage> createState() => _EquipmentPageState();
}

class _EquipmentPageState extends State<EquipmentPage> {
  late final _api = PulseApi(server: widget.server);
  final _items = <Equipment>[];
  final _bookings = <Booking>[];
  late final _access = StudentAccess(
    linked: widget.server != null,
    session: widget.session,
    onSession: widget.onSession,
  );
  String? get _cookie => _access.cookie;
  @override
  void initState() {
    super.initState();
    if (_cookie != null) _load();
  }

  String _next = '';
  bool _mine = false, _busy = false, _failed = false;

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load({bool more = false, bool? mine}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
      _mine = mine ?? _mine;
      if (!more) {
        _items.clear();
        _bookings.clear();
        _next = '';
      }
    });
    try {
      if (_cookie == null) return;
      if (_mine) {
        final page = await _api.bookings(_cookie!, _next);
        _bookings.addAll(page.items);
        _next = page.next;
      } else {
        final page = await _api.equipment(_cookie!, _next);
        _items.addAll(page.items);
        _next = page.next;
      }
    } catch (error) {
      _failed = true;
      if (mounted && _access.handle(error)) {
        _items.clear();
        _bookings.clear();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _range(DateTime start, DateTime end) {
    final local = MaterialLocalizations.of(context);
    DateTime moscow(DateTime date) =>
        date.toUtc().add(const Duration(hours: 3));
    String time(DateTime date) => local.formatTimeOfDay(
      TimeOfDay.fromDateTime(moscow(date)),
      alwaysUse24HourFormat: true,
    );
    return '${local.formatMediumDate(moscow(start))} · ${time(start)}–${time(end)} MSK';
  }

  Future<void> _choose(Equipment item) async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (!mounted || date == null) return;
    final start = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      helpText: 'MSK · ${tr(context, "Начало", "Start time")}',
    );
    if (!mounted || start == null) return;
    final end = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (start.hour + 1) % 24, minute: start.minute),
      helpText: 'MSK · ${tr(context, "Конец", "End time")}',
    );
    if (!mounted || end == null) return;
    DateTime instant(TimeOfDay value) => DateTime.utc(
      date.year,
      date.month,
      date.day,
      value.hour,
      value.minute,
    ).subtract(const Duration(hours: 3));
    final from = instant(start), to = instant(end);
    if (!from.isAfter(DateTime.now()) || !to.isAfter(from)) {
      CampusNotice.show(
        context,
        message: tr(
          context,
          'Выберите будущий интервал в пределах одного дня.',
          'Choose a future time range within one day.',
        ),
      );
      return;
    }
    await _confirm(
      tr(context, 'Забронировать', 'Reserve'),
      item.title,
      _range(from, to),
      () => _api.reserve(_cookie!, item, from, to),
    );
  }

  Future<void> _confirm(
    String action,
    String title,
    String range,
    Future<bool> Function() submit,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(range),
        actions: [
          CampusButton.text(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).backButtonTooltip),
          ),
          CampusButton.filled(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _busy) return;
    setState(() => _busy = true);
    bool done;
    try {
      done = await submit();
    } catch (_) {
      done = false;
    }
    if (!mounted) return;
    _busy = false;
    CampusNotice.show(
      context,
      message: done
          ? tr(context, 'Бронирования обновлены', 'Bookings updated')
          : tr(
              context,
              'Не удалось подтвердить изменение. Проверьте бронирования.',
              'Change unconfirmed. Check your bookings.',
            ),
    );
    await _load(mine: true);
  }

  @override
  Widget build(BuildContext context) {
    final mine = tr(context, 'Мои брони', 'My bookings');
    final catalog = tr(context, 'Каталог', 'Catalog');
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        title: Text(
          tr(context, 'Бронирование оборудования', 'Equipment booking'),
        ),
      ),
      body: CampusPageBody(
        child: CampusRefresh(
          onRefresh: () => _cookie == null ? Future.value() : _load(),
          child: TopBarScroll(
            builder: (inset) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: inset + AaPageLayout.insets(context),
              children: [
                if (!_access.needsAction) ...[
                  AaSegments<bool>(
                    options: const [false, true],
                    value: _mine,
                    labelFor: (v) => v ? mine : catalog,
                    onChanged: _busy ? null : (v) => _load(mine: v),
                  ),
                  const SizedBox(height: 12),
                  DashboardCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        if (!_busy &&
                            !_failed &&
                            _items.isEmpty &&
                            _bookings.isEmpty)
                          CampusListItem(
                            headline: tr(context, 'Нет записей', 'No records'),
                            showDivider: false,
                          ),
                        for (final item in _items)
                          CampusListItem(
                            headline: item.title,
                            navigation: item.enabled,
                            onTap: !item.enabled || _busy
                                ? null
                                : () => _choose(item),
                          ),
                        for (final booking in _bookings)
                          CampusListItem(
                            headline: booking.title,
                            supportingText: [
                              _range(booking.start, booking.end),
                              switch (booking.status) {
                                1 => tr(context, 'Забронировано', 'Reserved'),
                                2 => tr(context, 'Отменено', 'Cancelled'),
                                3 => tr(context, 'Завершено', 'Finished'),
                                4 => tr(context, 'На руках', 'Checked out'),
                                _ => '—',
                              },
                            ].join('\n'),
                            actions: booking.status != 1
                                ? null
                                : CampusButton.text(
                                    onPressed: _busy
                                        ? null
                                        : () => _confirm(
                                            tr(
                                              context,
                                              'Отменить бронь',
                                              'Cancel booking',
                                            ),
                                            booking.title,
                                            _range(booking.start, booking.end),
                                            () => _api.cancelBooking(
                                              _cookie!,
                                              booking,
                                            ),
                                          ),
                                    child: Text(
                                      tr(
                                        context,
                                        'Отменить бронь',
                                        'Cancel booking',
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (_busy)
                  const StudentServiceProgress()
                else if (_access.needsAction)
                  StudentAccessCard(access: _access, reload: () => _load())
                else if (_failed || _next.isNotEmpty)
                  CampusButton.text(
                    onPressed: () => _load(more: _next.isNotEmpty),
                    child: Text(
                      _failed
                          ? tr(context, 'Повторить', 'Retry')
                          : tr(context, 'Показать ещё', 'Load more'),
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
