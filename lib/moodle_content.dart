part of 'moodle_report.dart';

typedef CourseActivity = ({String title, String summary, Uri? link});
typedef CourseSection = ({
  String title,
  String summary,
  Uri? link,
  List<CourseActivity> items,
});

Uri? courseContentUri(Uri report) {
  final id = report.queryParameters['id'];
  if (id == null || courseReportUri(id) != report) return null;
  return Uri.https(_host, '/course/view.php', {'id': id});
}

// Never carry Moodle session, action or attempt parameters into a new request.
Uri? _readLink(String href, {required bool section}) {
  final u = Uri.tryParse(href);
  if (u == null || !_trusted(u) || u.host != _host) return null;
  final id = u.queryParameters['id'] ?? '';
  if (!RegExp(r'^[1-9]\d*$').hasMatch(id)) return null;
  if (section
      ? u.path != '/course/section.php'
      : !RegExp(r'^/mod/(page|quiz|assign|resource|folder|forum)/view\.php$')
            .hasMatch(u.path)) {
    return null;
  }
  return Uri.https(_host, u.path, {'id': id});
}

const _sectionsScript = r"""
(()=>{
 const root=document.querySelector('#region-main .course-content,main .course-content');
 if(!root)return null;
 const text=n=>(n?.innerText||'').trim();
 const sectionSelector='[data-for="section"],li.section.main';
 const sections=Array.from(root.querySelectorAll(sectionSelector));
 if(!sections.length)return null;
 return sections.map(s=>{
 const title=s.querySelector('[data-for="section_title"],.sectionname,.section-title');
 const rows=Array.from(s.querySelectorAll('li.activity,[data-for="cmitem"]')).filter(a=>a.closest(sectionSelector)===s);
 return [text(title),text(s.querySelector('.summary')),(location.pathname==='/course/section.php'?'':title?.querySelector('a[href]')?.href||''),rows.map(a=>{
 const name=a.querySelector('.instancename,.activityname');
 const label=a.querySelector('[data-activityname]')?.dataset.activityname||text(name);
 const link=a.querySelector('.activityname a[href],.activityinstance a[href],a.aalink[href]');
 const notes=['.availabilityinfo','.activity-dates','.description-inner,.contentwithoutlink'].map(selector=>text(a.querySelector(selector))).filter(Boolean);
 return [label,Array.from(new Set(notes)).join('\n'),link?.href||''];
 })];
 });
})()
""";

List<CourseSection> courseSections(Object? raw) {
  if (raw is! List) throw const FormatException();
  final result = <CourseSection>[];
  for (final row in raw) {
    if (row case [String title, String summary, String url, List entries]) {
      final items = <CourseActivity>[];
      for (final item in entries) {
        if (item case [String name, String note, String link]) {
          if (name.trim().isEmpty && note.trim().isEmpty) continue;
          items.add((
            title: name.trim(),
            summary: note.trim(),
            link: _readLink(link, section: false),
          ));
        } else {
          throw const FormatException();
        }
      }
      if (title.isEmpty && summary.isEmpty && items.isEmpty) continue;
      result.add((
        title: title,
        summary: summary,
        link: _readLink(url, section: true),
        items: items,
      ));
    } else {
      throw const FormatException();
    }
  }
  return result;
}

const _activityScript = r"""
(()=>{
 const root=document.querySelector('#region-main');
 if(!root||root.querySelector('.errorbox,.alert-danger'))return null;
 const blocks=root.querySelectorAll('#intro,.activity-dates,.activity-description,.box.generalbox.center.clearfix,.quizinfo,.quizattemptsummary,.submissionstatustable,.feedback,#page-content .generalbox,.generalbox#page-content,.box.py-3.generalbox');
 const fields=[];
 const picked=new Set();
 for(const row of root.querySelectorAll('.submissionstatustable tr,.feedback tr,.quizattemptsummary tbody tr')){
 if(!row.getClientRects().length)continue;
 const cells=Array.from(row.cells).filter(c=>c.getClientRects().length).map(c=>c.innerText.trim());
 if(cells.length<2||!cells[0])continue;
 fields.push([cells[0],cells.slice(1).join(' · ')]);
 picked.add(row.closest('table'));
 }
 const result=[];
 for(const node of blocks){
 if(!node.getClientRects().length||node.closest('form'))continue;
 if(Array.from(picked).some(t=>node.contains(t)))continue;
 const text=node.innerText.trim();
 if(text&&!result.some(t=>t.includes(text)))result.push(text);
 }
 const files=Array.from(root.querySelectorAll('a[href*="/pluginfile.php/"],#intro img[src],.generalbox img[src]')).filter(n=>n.getClientRects().length).map(n=>n.href||n.src);
 return {blocks:result,files,fields};
})()
""";

class CourseContents extends StatefulWidget {
  const CourseContents({
    super.key,
    required this.title,
    required this.sections,
  });
  final String title;
  final List<CourseSection> sections;
  @override
  State<CourseContents> createState() => _CourseContentsState();
}

class _CourseContentsState extends State<CourseContents> {
  String? kind;
  String category(CourseActivity a) => switch (a.link?.path) {
    '/mod/assign/view.php' => 'assign',
    '/mod/quiz/view.php' => 'quiz',
    '/mod/forum/view.php' => 'forum',
    '/mod/page/view.php' ||
    '/mod/folder/view.php' ||
    '/mod/resource/view.php' => 'files',
    _ => 'other',
  };
  Widget symbol(BuildContext context, CourseActivity a) {
    final (icon, hue) = switch (a.link?.path) {
      '/mod/assign/view.php' => (Icons.assignment_outlined, 2),
      '/mod/quiz/view.php' => (Icons.quiz_outlined, 1),
      '/mod/forum/view.php' => (Icons.forum_outlined, 4),
      '/mod/page/view.php' => (Icons.article_outlined, 0),
      '/mod/folder/view.php' => (Icons.folder_outlined, 2),
      '/mod/resource/view.php' => (Icons.attach_file_rounded, 0),
      _ => (Icons.notes_rounded, 5),
    };
    return _Symbol(
      icon,
      a.link == null
          ? Theme.of(context).colorScheme.onSurfaceVariant
          : _ink(context, hue),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = widget.title;
    final sections = widget.sections;
    final all = sections.expand((s) => s.items);
    final filters = {
      'forum': (Icons.forum_outlined, tr(context, 'Форум', 'Forum'), 4),
      'assign': (
        Icons.assignment_outlined,
        tr(context, 'Задания', 'Assignments'),
        2,
      ),
      'quiz': (Icons.quiz_outlined, tr(context, 'Тесты', 'Quizzes'), 1),
      'files': (Icons.folder_outlined, tr(context, 'Файлы', 'Files'), 0),
    };
    final options = filters.keys
        .where((key) => all.any((a) => category(a) == key))
        .toList();
    void open(Uri link, String name) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => link.path == '/mod/resource/view.php'
            ? _FileView(link, name)
            : _ReadReport(link, name),
      ),
    );
    return TopBarScroll(
      builder: (inset) => ListView(
        padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 40),
        children: [
          Text(title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 18),
          if (options.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final k in options)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: kind == k,
                        showCheckmark: false,
                        avatar: Icon(
                          filters[k]!.$1,
                          color: _ink(context, filters[k]!.$3),
                          size: 18,
                        ),
                        label: Text(filters[k]!.$2),
                        onSelected: (v) => setState(() => kind = v ? k : null),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (sections.isEmpty) Text(tr(context, 'Нет записей', 'No records')),
          for (final (i, s) in sections.indexed)
            if (kind == null || s.items.any((a) => category(a) == kind))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DashboardCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    key: ValueKey((kind, i)),
                    initiallyExpanded:
                        kind != null || i == 0 || sections.length == 1,
                    leading: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: FittedBox(
                        child: Text(
                          '${i + 1}'.padLeft(2, '0'),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: _ink(context, 0),
                          ),
                        ),
                      ),
                    ),
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: Text(
                      s.title.isEmpty ? '${i + 1}' : s.title,
                      style: theme.textTheme.titleMedium,
                    ),
                    children: [
                      if (kind == null && s.summary.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: SelectableText(s.summary),
                        ),
                      if (s.link != null && s.items.isEmpty)
                        CampusButton.text(
                          onPressed: () => open(s.link!, s.title),
                          child: Text(
                            tr(context, 'Открыть раздел', 'Open section'),
                          ),
                        ),
                      for (final a in s.items)
                        if (kind == null || category(a) == kind)
                          ListTile(
                            leading: symbol(context, a),
                            title: Text(a.title.isEmpty ? a.summary : a.title),
                            subtitle: a.summary.isEmpty || a.title.isEmpty
                                ? null
                                : Text(a.summary),
                            trailing: a.link == null
                                ? null
                                : const Icon(Icons.chevron_right_rounded),
                            onTap: a.link == null
                                ? null
                                : () => open(a.link!, a.title),
                          ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _ActivityText extends StatelessWidget {
  const _ActivityText(
    this.title,
    this.blocks,
    this.files,
    this.fields,
    this.path,
  );
  final List<(String, String)> fields;
  final String path;
  final List<Uri> files;
  final String title;
  final List<String> blocks;
  @override
  Widget build(BuildContext context) => TopBarScroll(
    builder: (inset) => ListView(
      padding: inset + const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        Row(
          children: [
            _Symbol(
              switch (path) {
                '/mod/quiz/view.php' => Icons.quiz_outlined,
                '/mod/assign/view.php' => Icons.assignment_outlined,
                '/mod/folder/view.php' => Icons.folder_outlined,
                _ => Icons.article_outlined,
              },
              _ink(context, path.contains('quiz') ? 1 : 2),
              size: 50,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        if (fields.isNotEmpty) ...[
          const SizedBox(height: 18),
          DashboardCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (k, v)) in fields.indexed) ...[
                  if (i > 0) const Divider(height: 22),
                  Text(
                    k,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    v,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ],
            ),
          ),
        ],
        if (files.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            tr(context, 'Файлы', 'Files'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          DashboardCard(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [for (final file in files) _AttachmentRow(file)],
            ),
          ),
        ],
        for (final block in blocks)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: SelectableText(
              block,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(height: 1.55),
            ),
          ),
      ],
    ),
  );
}

class _AttachmentRow extends StatelessWidget {
  const _AttachmentRow(this.file);
  final Uri file;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: file.path.toLowerCase().endsWith('.pdf')
        ? _Symbol(Icons.picture_as_pdf_outlined, _ink(context, 3))
        : _Symbol(Icons.image_outlined, _ink(context, 4)),
    title: Text(file.pathSegments.last),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: () => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _FileView(file, file.pathSegments.last),
      ),
    ),
  );
}
