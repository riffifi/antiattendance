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
      : !RegExp(r'^/mod/(page|quiz|assign|resource|folder)/view\.php$')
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
 const result=[];
 for(const node of blocks){
 if(!node.getClientRects().length||node.closest('form'))continue;
 const text=node.innerText.trim();
 if(text&&!result.some(t=>t.includes(text)))result.push(text);
 }
 const files=Array.from(root.querySelectorAll('a[href*="/pluginfile.php/"],#intro img[src],.generalbox img[src]')).filter(n=>n.getClientRects().length).map(n=>n.href||n.src);
 return {blocks:result,files};
})()
""";

class CourseContents extends StatelessWidget {
  const CourseContents({
    super.key,
    required this.title,
    required this.sections,
  });
  final String title;
  final List<CourseSection> sections;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          if (sections.isEmpty) Text(tr(context, 'Нет записей', 'No records')),
          for (final (i, s) in sections.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DashboardCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  initiallyExpanded: i == 0 || sections.length == 1,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(
                    s.title.isEmpty ? '${i + 1}' : s.title,
                    style: theme.textTheme.titleMedium,
                  ),
                  children: [
                    if (s.summary.isNotEmpty)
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
                      ListTile(
                        leading: Icon(
                          switch (a.link?.path) {
                            '/mod/quiz/view.php' => Icons.quiz_outlined,
                            '/mod/assign/view.php' => Icons.assignment_outlined,
                            '/mod/page/view.php' => Icons.article_outlined,
                            '/mod/resource/view.php' =>
                              Icons.attach_file_rounded,
                            '/mod/folder/view.php' => Icons.folder_outlined,
                            _ => Icons.notes_rounded,
                          },
                          color: a.link == null
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.primary,
                        ),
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
  const _ActivityText(this.title, this.blocks, this.files);
  final List<Uri> files;
  final String title;
  final List<String> blocks;
  @override
  Widget build(BuildContext context) => TopBarScroll(
    builder: (inset) => ListView(
      padding: inset + const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        for (final file in files)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.attach_file_rounded),
            title: Text(file.pathSegments.last),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => _FileView(file, file.pathSegments.last),
              ),
            ),
          ),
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
