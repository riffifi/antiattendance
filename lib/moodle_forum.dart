part of 'moodle_report.dart';

const _forumScript = r"""
(()=>{
 const root=document.querySelector('#region-main');
 if(!root || root.querySelector('.errorbox,.alert-danger'))return null;
 const text=n=>(n?.innerText||'').trim();
 const topics=[];
 for(const row of root.querySelectorAll('tr.discussion,[data-region="discussion-list-item"]')){
   const link=row.querySelector('.topic a[href*="/mod/forum/discuss.php"]');
   if(!link||!link.getClientRects().length)continue;
   topics.push([link.href,text(link)||link.title,text(row.querySelector('.author')),text(row.querySelector('.lastpost time,.lastpost a[href*="discuss.php"],td.text-start time')),text(row.querySelector('.replies,td.text-center > span:first-child'))]);
 }
 const posts=[];
 const selector='article[data-region="post"],article[data-post-id],div.forumpost[data-post-id]';
 for(const post of root.querySelectorAll(selector)){
   const own=sel=>Array.from(post.querySelectorAll(sel)).filter(n=>n.closest(selector)===post && n.getClientRects().length);
   const body=own('.post-content-container,.posting.fullpost,.post-content')[0];
   if(!body)continue;
   const subject=text(own('[data-region-content="forum-post-core-subject"],.subject,header h3')[0]);
   const byline=text(own('header .mb-3,.author')[0])||text(own('header time')[0]);
   const files=own('a[href*="/pluginfile.php/"],.post-content-container img[src]').map(n=>n.href||n.src);
   posts.push([subject,byline,text(body),files]);
 }
 if(!topics.length&&!posts.length&&!root.querySelector('.forumnodiscuss'))return null;
 const pages=Array.from(root.querySelectorAll('.pagination a[href],.paging a[href]')).map(a=>a.href);
 return {topics,posts,pages};
})()
""";

typedef ForumTopic = ({
  Uri uri,
  String title,
  String author,
  String latest,
  String replies,
});
typedef ForumPost = ({
  String title,
  String author,
  String body,
  List<Uri> files,
});
typedef ForumPage = ({
  List<ForumTopic> topics,
  List<ForumPost> posts,
  Set<int> pages,
});

ForumPage forumPage(Object? raw, Uri source) {
  if (raw is! Map ||
      raw['topics'] is! List ||
      raw['posts'] is! List ||
      raw['pages'] is! List) {
    throw const FormatException();
  }
  final topics = <Uri, ForumTopic>{};
  final posts = <ForumPost>[];
  final pages = <int>{};
  for (final item in raw['topics'] as List) {
    if (item case [
      String href,
      String title,
      String author,
      String latest,
      String replies,
    ]) {
      final u = Uri.tryParse(href);
      if (u == null ||
          !_trusted(u) ||
          u.host != _host ||
          u.path != '/mod/forum/discuss.php' ||
          title.trim().isEmpty) {
        continue;
      }
      final id = u.queryParameters['d'] ?? '';
      if (!RegExp(r'^[1-9]\d*$').hasMatch(id)) continue;
      final uri = Uri.https(_host, u.path, {'d': id});
      topics[uri] = (
        uri: uri,
        title: title.trim(),
        author: author,
        latest: latest,
        replies: RegExp(r'^\d+$').hasMatch(replies) ? replies : '',
      );
    } else {
      throw const FormatException();
    }
  }
  for (final item in raw['posts'] as List) {
    if (item case [String title, String author, String body, List files]) {
      posts.add((
        title: title,
        author: author,
        body: body,
        files: activityFiles(files),
      ));
    } else {
      throw const FormatException();
    }
  }
  if (source.path == '/mod/forum/view.php') {
    for (final href in (raw['pages'] as List).whereType<String>()) {
      final target = Uri.tryParse(href);
      if (target == null ||
          !_trusted(target) ||
          target.host != _host ||
          target.path != source.path ||
          target.queryParameters['id'] != source.queryParameters['id']) {
        continue;
      }
      final n = int.tryParse(
        target.queryParameters['page'] ?? target.queryParameters['p'] ?? '',
      );
      if (n != null && n >= 0) pages.add(n);
    }
  }
  return (topics: topics.values.toList(), posts: posts, pages: pages);
}

class MoodleForum extends StatefulWidget {
  const MoodleForum({
    super.key,
    required this.data,
    required this.title,
    required this.page,
    required this.onPage,
  });
  final ForumPage data;
  final String title;
  final int page;
  final ValueChanged<int> onPage;
  @override
  State<MoodleForum> createState() => _ForumState();
}

class _ForumState extends State<MoodleForum> {
  String filter = '';
  bool match(String value) => value.toLowerCase().contains(filter);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = widget.data;
    final topics = data.topics
        .where((t) => match(t.title) || match(t.author))
        .toList();
    final posts = data.posts
        .where((p) => match(p.title) || match(p.author) || match(p.body))
        .toList();
    final page = widget.page;
    return TopBarScroll(
      builder: (inset) => ListView.builder(
        padding: inset + const EdgeInsets.fromLTRB(16, 6, 16, 40),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: topics.length + posts.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 14),
                if (data.topics.length + data.posts.length > 1)
                  CampusTextField(
                    label: tr(context, 'Поиск на странице', 'Search this page'),
                    leading: const Icon(Icons.search_rounded),
                    onChanged: (s) =>
                        setState(() => filter = s.toLowerCase().trim()),
                  ),
                const SizedBox(height: 14),
              ],
            );
          }
          if (index == topics.length + posts.length + 1) {
            return Column(
              children: [
                if (posts.isEmpty && topics.isEmpty)
                  Text(
                    filter.isEmpty
                        ? tr(context, 'Нет записей', 'No records')
                        : tr(context, 'Ничего не найдено', 'No matches found'),
                  ),
                if (page > 0 || data.pages.contains(page + 1))
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: tr(
                          context,
                          'Предыдущая страница',
                          'Previous page',
                        ),
                        onPressed: page > 0
                            ? () => widget.onPage(page - 1)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text('${page + 1}'),
                      IconButton(
                        tooltip: tr(context, 'Следующая страница', 'Next page'),
                        onPressed: data.pages.contains(page + 1)
                            ? () => widget.onPage(page + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
              ],
            );
          }
          if (index <= topics.length) {
            final t = topics[index - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DashboardCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: _Symbol(
                    Icons.forum_outlined,
                    _ink(context, index - 1),
                  ),
                  title: Text(t.title, style: theme.textTheme.titleMedium),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (t.author.isNotEmpty) Text(t.author),
                      if (t.latest.isNotEmpty)
                        Text(
                          '${tr(context, "Последнее сообщение", "Latest post")} · ${t.latest}',
                        ),
                      if (t.replies.isNotEmpty)
                        Text(
                          '${tr(context, "Ответы", "Replies")} · ${t.replies}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _ReadReport(t.uri, t.title),
                    ),
                  ),
                ),
              ),
            );
          }
          final post = posts[index - topics.length - 1];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (post.title.isNotEmpty && post.title != widget.title)
                Text(post.title, style: theme.textTheme.titleMedium),
              if (post.author.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      _Symbol(
                        Icons.person_outline_rounded,
                        _ink(context, index - 1),
                        size: 34,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          post.author,
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              if (post.body.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: SelectableText(
                    post.body,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
                  ),
                ),
              for (final file in post.files) _AttachmentRow(file),
              const Divider(height: 28),
            ],
          );
        },
      ),
    );
  }
}
