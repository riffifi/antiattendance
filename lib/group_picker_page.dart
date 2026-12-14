import 'package:antiattendance/frontend/typography.dart';

import 'campus_design.dart';

import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'schedule_api.dart';

class GroupPickerPage extends StatefulWidget {
  const GroupPickerPage({super.key, required this.api});
  final ScheduleApi api;

  @override
  State<GroupPickerPage> createState() => _GroupPickerPageState();
}

class _GroupPickerPageState extends State<GroupPickerPage> {
  final _controller = TextEditingController();
  List<ScheduleGroup> _groups = [];
  String? _error;
  bool _loading = false;
  bool _searched = false, _choosing = false;
  int _generation = 0;

  @override
  void dispose() {
    ++_generation;
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_loading) return;
    final generation = ++_generation;
    final query = _controller.text.trim();
    if (query.length < 2) {
      setState(() {
        _groups = [];
        _loading = false;
        _error = null;
        _searched = false;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _groups = [];
      _loading = true;
      _error = null;
      _searched = true;
    });
    try {
      final groups = await widget.api.searchGroups(query);
      if (mounted && generation == _generation) {
        setState(() => _groups = groups);
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = tr(
            context,
            'Не удалось найти группы.',
            'Could not search groups.',
          ),
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _choose(ScheduleGroup group) {
    if (_choosing || ModalRoute.of(context)?.isCurrent == false) return;
    _choosing = true;
    FocusScope.of(context).unfocus();
    Navigator.pop(context, group);
  }

  @override
  Widget build(BuildContext context) => CampusScaffold(
    appBar: CampusAppBar(
      title: Text(tr(context, 'Выбрать группу', 'Choose group')),
      automaticallyImplyLeading: true,
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: CampusTextField(
                  controller: _controller,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) {
                    ++_generation;
                    setState(() {
                      _groups = [];
                      _error = null;
                      _loading = false;
                      _searched = false;
                    });
                  },
                  label: tr(
                    context,
                    'Например, ИНБО-10-23',
                    'For example, ИНБО-10-23',
                  ),
                  trailing: CampusTextAction(
                    icon: Icons.search_rounded,
                    onPressed: _loading || _controller.text.trim().length < 2
                        ? null
                        : _search,
                    tooltip: tr(context, 'Поиск', 'Search'),
                    label: tr(context, 'Поиск', 'Search'),
                  ),
                  onSubmitted: (_) => _search(),
                ),
              ),
              if (_loading) const CampusProgress.linear(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: AaText(
                    _error!,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              Expanded(
                child: _groups.isEmpty && !_loading && _error == null
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _searched
                              ? tr(
                                  context,
                                  'Группы не найдены. Попробуйте другое название.',
                                  'No groups found. Try another name.',
                                )
                              : tr(
                                  context,
                                  'Введите минимум два символа и нажмите поиск.',
                                  'Enter at least two characters and search.',
                                ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: _groups.length,
                        itemBuilder: (context, index) {
                          final group = _groups[index];
                          return CampusReveal(
                            key: ValueKey(group.id),
                            child: CampusListItem(
                              headline: (group.name),
                              onTap: () => _choose(group),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
