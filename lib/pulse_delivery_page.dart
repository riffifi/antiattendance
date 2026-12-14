import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'l10n.dart';
import 'pulse_api.dart';

class PulseDeliveryPage extends StatefulWidget {
  const PulseDeliveryPage({super.key, required this.api, required this.cookie});
  final PulseApi api;
  final String cookie;
  @override
  State<PulseDeliveryPage> createState() => _PulseDeliveryPageState();
}

class _PulseDeliveryPageState extends State<PulseDeliveryPage> {
  late Future<List<NoticeCategory>> categories = widget.api.noticeCategories(
    widget.cookie,
  );
  final changes = <(String, DeliveryChannel), bool>{};
  bool saving = false;
  Future<void> save() async {
    setState(() => saving = true);
    try {
      await widget.api.updateDelivery(widget.cookie, changes);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Не удалось сохранить изменения.',
            'Could not save changes.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = [
      tr(context, 'Электронная почта', 'Email'),
      tr(context, 'Телефон', 'Phone'),
      tr(context, 'Push-уведомления', 'Push notifications'),
      'MAX',
    ];
    return PopScope(
      canPop: !saving,
      child: CampusScaffold(
        scrollBehind: true,
        appBar: CampusAppBar(
          title: Text(tr(context, 'Каналы уведомлений', 'Delivery channels')),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: CampusButton.filled(
              onPressed: saving || changes.isEmpty ? null : save,
              child: Text(tr(context, 'Сохранить', 'Save')),
            ),
          ),
        ),
        body: FutureBuilder(
          future: categories,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: CampusButton.text(
                  onPressed: () => setState(
                    () =>
                        categories = widget.api.noticeCategories(widget.cookie),
                  ),
                  child: Text(tr(context, 'Повторить', 'Retry')),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CampusProgress.compact());
            }
            final rows = snapshot.requireData;
            if (rows.isEmpty) {
              return Center(
                child: Text(tr(context, 'Нет записей', 'No records')),
              );
            }
            return TopBarScroll(
              builder: (inset) => ListView(
                padding: inset + const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  if (saving) const CampusProgress.linear(),
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DashboardCard(
                        child: CampusDisclosure(
                          key: ValueKey(row.id),
                          title: row.title,
                          subtitle: row.description.isEmpty
                              ? null
                              : row.description,
                          children: [
                            for (final option in row.channels.entries)
                              CampusListItem(
                                headline: names[option.key.index],
                                showDivider: false,
                                trailing: CampusSwitch(
                                  label:
                                      '${row.title} · ${names[option.key.index]}',
                                  value:
                                      changes[(row.id, option.key)] ??
                                      option.value.enabled,
                                  onChanged: saving || !option.value.editable
                                      ? null
                                      : (value) => setState(() {
                                          final key = (row.id, option.key);
                                          if (value == option.value.enabled) {
                                            changes.remove(key);
                                          } else {
                                            changes[key] = value;
                                          }
                                        }),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
