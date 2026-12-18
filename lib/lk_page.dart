import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import 'campus_design.dart';
import 'frontend/dashboard_card.dart';
import 'l10n.dart';
import 'university_directory_page.dart';

const _host = 'lk.mirea.ru';
final _home = Uri.https(_host, '/');
final _sso = Uri.https(_host, '/auth/sso.php');
bool _trusted(Uri u) =>
    u.scheme == 'https' &&
    u.userInfo.isEmpty &&
    !u.hasPort &&
    {_host, 'sso.mirea.ru'}.contains(u.host);

/// Menu links only. Exclude action parameters, files and account operations.
bool lkDestination(Uri u) {
  if (!_trusted(u) || u.host != _host || u.hasQuery || u.hasFragment) {
    return false;
  }
  return RegExp(
        r'^/(services|student|education|personal|profile|study|documents|news|messages|schedule|resources|portfolio|payments|applications)(/[a-zA-Z0-9_-]+)*/(index\.php)?$',
      ).hasMatch(u.path) &&
      !RegExp(
        r'delete|remove|send|logout|submit|cancel|approve|confirm|edit|create|reset|revoke|unsubscribe',
        caseSensitive: false,
      ).hasMatch(u.path);
}

typedef LkItem = ({String label, Uri uri});
typedef LkRecord = ({String title, List<(String, String)> fields});

class LkData {
  const LkData(this.links, this.records, this.form);
  final List<LkItem> links;
  final List<LkRecord> records;
  final bool form;
  factory LkData.parse(Object? raw, Uri current) {
    if (raw is! Map || raw['links'] is! List || raw['records'] is! List) {
      throw const FormatException();
    }
    final links = <Uri, String>{};
    final records = <LkRecord>[];
    for (final item in raw['links']) {
      if (item case [String title, String href]) {
        final uri = Uri.tryParse(href);
        if (uri == null || title.trim().isEmpty || uri == current) continue;
        if (lkDestination(uri) ||
            uri == Uri.https('student.mirea.ru', '/help/') ||
            uri == Uri.https('online-edu.mirea.ru', '/login/')) {
          links.putIfAbsent(uri, () => title.trim());
        }
      }
    }
    for (final item in raw['records']) {
      if (item case [String title, List rows]) {
        final fields = <(String, String)>[];
        for (final row in rows) {
          if (row case [String name, String value]) {
            if (value.trim().isNotEmpty) {
              fields.add((name.trim(), value.trim()));
            }
          }
        }
        if (fields.isNotEmpty) {
          records.add((title: title.trim(), fields: fields));
        }
      }
    }
    return LkData(
      [for (final e in links.entries) (label: e.value, uri: e.key)],
      records,
      raw['form'] == true,
    );
  }
}

// Return displayed labels and table cells only. Never read inputs or hidden values.
const _read = r"""
(()=>{
const root=document.querySelector('main,[role=main],#content')||document.body;
const visible=e=>e&&e.getClientRects().length&&getComputedStyle(e).visibility==='visible'&&!e.closest('[hidden],[aria-hidden=true],form,dialog');
const text=e=>visible(e)?e.innerText.trim():'';
const links=Array.from(document.querySelectorAll('a[href]')).filter(a=>visible(a)&&!a.onclick&&!a.hasAttribute('download')&&text(a)).map(a=>[text(a),a.href]);
const records=[];
for(const dl of root.querySelectorAll('dl')){
 const rows=Array.from(dl.querySelectorAll('dt')).filter(visible).map(t=>[text(t),text(t.nextElementSibling)]);
 if(rows.length)records.push([text(dl.previousElementSibling?.matches('h2,h3,h4')?dl.previousElementSibling:null),rows]);
}
for(const table of root.querySelectorAll('table')){
 if(!visible(table))continue;
 const heading=table.tHead?.rows[0]||Array.from(table.rows).find(r=>r.querySelector('th')&&!r.querySelector('td'));
 const labels=Array.from(heading?.cells||[]).map(text);
 for(const row of table.rows){
  if(!visible(row)||row===heading||row.closest('table')!==table)continue;
  const cells=Array.from(row.cells).map(text);
  if(!cells.some(Boolean))continue;
  if(!labels.length&&cells.length===2)records.push(['',[[cells[0],cells[1]]]]);
  else records.push([cells[0],cells.slice(1).map((v,i)=>[labels[i+1]||'',v])]);
 }
}
return {links,records,form:!!root.querySelector('form textarea,form input[type=file],form select')};
})()
""";

class LkPage extends StatefulWidget {
  const LkPage({super.key, this.item});
  final LkItem? item;
  @override
  State<LkPage> createState() => _LkState();
}

class _LkState extends State<LkPage> {
  LkData? data;
  bool login = false, failed = false, signing = false;
  int attempt = 0;
  Timer? timer;
  Uri get target => widget.item?.uri ?? _home;
  void arm() {
    timer?.cancel();
    timer = Timer(const Duration(seconds: 35), () => fail(attempt));
  }

  void fail(int id) {
    if (!mounted || id != attempt || data != null || failed) return;
    timer?.cancel();
    setState(() => failed = true);
  }

  @override
  void initState() {
    super.initState();
    arm();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void reload({bool signIn = false}) {
    setState(() {
      attempt++;
      login = false;
      failed = false;
      signing = signIn;
      data = null;
    });
    arm();
  }

  Widget browser(int id) {
    if (target != _home && !lkDestination(target)) {
      return const SizedBox.shrink();
    }
    return Stack(
      children: [
        Positioned.fill(
          child: InAppWebView(
            key: ValueKey(id),
            initialUrlRequest: URLRequest(
              url: WebUri((signing ? _sso : target).toString()),
            ),
            initialSettings: InAppWebViewSettings(
              useShouldOverrideUrlLoading: true,
              allowFileAccess: false,
              allowContentAccess: false,
            ),
            shouldOverrideUrlLoading: (_, a) async {
              final url = a.request.url;
              if (url != null && _trusted(url)) {
                return NavigationActionPolicy.ALLOW;
              }
              if (a.isForMainFrame == true) fail(id);
              return NavigationActionPolicy.CANCEL;
            },
            onReceivedError: (_, r, e) {
              if (r.isForMainFrame == true) fail(id);
            },
            onReceivedHttpError: (_, r, e) {
              if (r.isForMainFrame == true) fail(id);
            },
            onLoadStart: (_, u) {
              if (!mounted || id != attempt || failed || data != null) return;
              if (u == null || !_trusted(u)) {
                fail(id);
                return;
              }
              if (login && u.host == _host) setState(() => login = false);
              arm();
            },
            onLoadStop: (c, u) async {
              if (!mounted || id != attempt || failed || data != null) return;
              if (u == null || !_trusted(u)) {
                fail(id);
                return;
              }
              timer?.cancel();
              if (u.host == 'sso.mirea.ru' || u.path == '/auth.php') {
                setState(() {
                  login = true;
                  signing = u.host == 'sso.mirea.ru';
                });
                return;
              }
              if (u.path.startsWith('/auth/')) {
                arm();
                return;
              }
              if (signing && widget.item != null && u.path != target.path) {
                reload();
                return;
              }
              try {
                final raw = await c
                    .evaluateJavascript(source: _read)
                    .timeout(const Duration(seconds: 8));
                if (!mounted || id != attempt || failed || data != null) return;
                final result = LkData.parse(raw, u);
                setState(() => data = result);
              } catch (_) {
                fail(id);
              }
            },
          ),
        ),
        if (!login || !signing)
          Positioned.fill(
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: login
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.account_balance_rounded,
                              size: 60,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              tr(context, 'Личный кабинет', 'Student portal'),
                              style: Theme.of(context).textTheme.headlineSmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),
                            CampusButton.filled(
                              onPressed: () => reload(signIn: true),
                              child: Text(
                                tr(
                                  context,
                                  'Войти через МИРЭА',
                                  'Sign in with MIREA',
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const CampusProgress.compact(),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => CampusScaffold(
    appBar: CampusAppBar(
      title: Text(
        widget.item?.label ?? tr(context, 'Личный кабинет', 'Student portal'),
      ),
      actions: [
        IconButton(
          tooltip: tr(context, 'Обновить', 'Refresh'),
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => reload(),
        ),
      ],
    ),
    body: failed
        ? Center(
            child: CampusButton.filled(
              onPressed: () => reload(),
              child: Text(tr(context, 'Повторить', 'Retry')),
            ),
          )
        : data == null
        ? browser(attempt)
        : LkDashboard(
            data: data!,
            open: (item) {
              Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => switch (item.uri.host) {
                    'student.mirea.ru' => const UniversityDirectoryPage(
                      handbook: true,
                    ),
                    'online-edu.mirea.ru' => const UniversityDirectoryPage(),
                    _ => LkPage(item: item),
                  },
                ),
              );
            },
          ),
  );
}

class LkDashboard extends StatefulWidget {
  const LkDashboard({super.key, required this.data, required this.open});
  final LkData data;
  final ValueChanged<LkItem> open;
  @override
  State<LkDashboard> createState() => _DashboardState();
}

class _DashboardState extends State<LkDashboard> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    bool match(String s) => s.toLowerCase().contains(query);
    final links = widget.data.links.where((l) => match(l.label)).toList();
    final records = widget.data.records
        .where(
          (r) =>
              match(r.title) || r.fields.any((f) => match('${f.$1} ${f.$2}')),
        )
        .toList();
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (widget.data.links.length + widget.data.records.length > 4)
          CampusTextField(
            label: tr(context, 'Поиск', 'Search'),
            leading: const Icon(Icons.search_rounded),
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
          ),
        if (widget.data.form)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              tr(
                context,
                'Отправка этой формы пока недоступна в приложении.',
                'This form cannot be submitted in the app yet.',
              ),
            ),
          ),
        for (final record in records)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: DashboardCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (record.title.isNotEmpty)
                    Text(record.title, style: theme.textTheme.titleMedium),
                  for (final field in record.fields) ...[
                    const SizedBox(height: 8),
                    if (field.$1.isNotEmpty)
                      Text(
                        field.$1,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    SelectableText(field.$2, style: theme.textTheme.bodyLarge),
                  ],
                ],
              ),
            ),
          ),
        if (links.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: DashboardCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final item in links)
                    CampusListItem(
                      headline: item.label,
                      navigation: true,
                      showDivider: item != links.last,
                      onTap: () => widget.open(item),
                      leading: Icon(switch (item.uri.pathSegments.first) {
                        'education' ||
                        'study' ||
                        'login' => Icons.school_outlined,
                        'documents' ||
                        'applications' => Icons.description_outlined,
                        'profile' || 'personal' => Icons.person_outline,
                        'messages' => Icons.mail_outline,
                        'payments' => Icons.payments_outlined,
                        'schedule' => Icons.calendar_month_outlined,
                        _ => Icons.dashboard_outlined,
                      }, color: theme.colorScheme.primary),
                    ),
                ],
              ),
            ),
          ),
        if (links.isEmpty && records.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 52),
            child: Text(
              query.isEmpty
                  ? tr(context, 'Нет записей', 'No records')
                  : tr(context, 'Ничего не найдено', 'No matches found'),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}
