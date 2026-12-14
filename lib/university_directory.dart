import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' show parse;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

enum DirectoryKind { handbook, article, catalog, category, course, search }

class DirectoryItem {
  const DirectoryItem(this.kind, this.id, this.title, {this.subtitle = ''});
  final DirectoryKind kind;
  final String id, title, subtitle;
  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'id': id,
    'title': title,
    'subtitle': subtitle,
  };
  factory DirectoryItem.read(Map<String, dynamic> row) => DirectoryItem(
    DirectoryKind.values.byName(row['kind']),
    row['id'],
    row['title'],
    subtitle: row['subtitle'],
  );
}

class DirectoryData {
  const DirectoryData({
    this.rows = const [],
    this.paragraphs = const [],
    this.more = false,
    this.offline = false,
  });
  final List<DirectoryItem> rows;
  final List<String> paragraphs;
  final bool more, offline;
  Map<String, dynamic> toJson() => {
    'rows': rows,
    'paragraphs': paragraphs,
    'more': more,
  };
  factory DirectoryData.cached(Map<String, dynamic> json) => DirectoryData(
    rows: [for (final row in json['rows']) DirectoryItem.read(row)],
    paragraphs: List<String>.from(json['paragraphs']),
    more: json['more'],
    offline: true,
  );
}

/// Anonymous university content only. Never follow a page-supplied link or
/// attach session cookies to a directory request.
class UniversityDirectory {
  UniversityDirectory({
    http.Client? client,
    this.cacheDirectory = getTemporaryDirectory,
  }) : _http = client ?? http.Client();
  final http.Client _http;
  final Future<Directory> Function() cacheDirectory;
  void close() => _http.close();

  Uri address(DirectoryItem item, int page) {
    const education = 'online-edu.mirea.ru';
    if (item.kind == DirectoryKind.handbook) {
      return Uri.https('student.mirea.ru', '/help/');
    }
    if (item.kind == DirectoryKind.article) {
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(item.id)) {
        throw const FormatException();
      }
      return Uri.https('student.mirea.ru', '/help/section/${item.id}/');
    }
    if ((item.kind == DirectoryKind.category ||
            item.kind == DirectoryKind.course) &&
        !RegExp(r'^[1-9]\d*$').hasMatch(item.id)) {
      throw const FormatException();
    }
    if (item.kind == DirectoryKind.course) {
      return Uri.https(education, '/course/info.php', {'id': item.id});
    }
    final search = item.kind == DirectoryKind.search;
    final params = {
      if (search) 'search': item.id,
      if (item.kind == DirectoryKind.category) 'categoryid': item.id,
      if (page > 0) ...{
        if (!search) 'browse': 'courses',
        'page': '$page',
        'perpage': '20',
      },
    };
    return Uri.https(
      education,
      search ? '/course/search.php' : '/course/index.php',
      params.isEmpty ? null : params,
    );
  }

  Future<DirectoryData> load(DirectoryItem item, {int page = 0}) async {
    final uri = address(item, page);
    File? cache;
    // Search terms are ephemeral.
    if (item.kind != DirectoryKind.search) {
      try {
        cache = File(
          '${(await cacheDirectory()).path}/directory-${sha256.convert(utf8.encode(uri.toString()))}.json',
        );
      } catch (_) {}
    }
    try {
      final request = http.Request('GET', uri)..followRedirects = false;
      const timeout = Duration(seconds: 15);
      final response = await _http.send(request).timeout(timeout);
      if (response.statusCode != 200) throw const FormatException();
      final bytes = <int>[];
      await for (final part in response.stream.timeout(timeout)) {
        if (bytes.length + part.length > 3000000) throw const FormatException();
        bytes.addAll(part);
      }
      final result = decode(item, utf8.decode(bytes), page: page);
      try {
        await cache?.writeAsString(jsonEncode(result));
      } catch (_) {}
      return result;
    } catch (_) {
      if (cache != null && await cache.exists()) {
        return DirectoryData.cached(jsonDecode(await cache.readAsString()));
      }
      rethrow;
    }
  }

  static DirectoryData decode(
    DirectoryItem item,
    String markup, {
    int page = 0,
  }) {
    final doc = parse(markup);
    String clean(Element? e) =>
        (e?.text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final entries = <DirectoryItem>[];
    if (item.kind == DirectoryKind.handbook) {
      for (final a in doc.querySelectorAll('article a[href]')) {
        final match = RegExp(r'^/help/section/([a-zA-Z0-9_-]+)/?$')
            .firstMatch(a.attributes['href']!);
        if (match != null && clean(a).isNotEmpty) {
          entries.add(
            DirectoryItem(DirectoryKind.article, match[1]!, clean(a)),
          );
        }
      }
      if (entries.isEmpty) throw const FormatException();
      return DirectoryData(rows: entries);
    }
    if (item.kind == DirectoryKind.article) {
      final content = doc.querySelector('.container.g-pt-20.g-pb-20');
      if (content == null) throw const FormatException();
      for (final node in content.querySelectorAll(
        'script,style,footer,a[href="/help"],a[href="/help/"]',
      )) {
        node.remove();
      }
      for (final br in content.querySelectorAll('br')) {
        br.replaceWith(Text('\n'));
      }
      final lines = content.children
          .map((e) => e.text.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (lines.isEmpty) throw const FormatException();
      return DirectoryData(paragraphs: lines);
    }
    final courses = doc.querySelectorAll('.coursebox[data-courseid]');
    if (item.kind == DirectoryKind.course) {
      final course = courses
          .where((e) => e.attributes['data-courseid'] == item.id)
          .firstOrNull;
      if (course == null) throw const FormatException();
      return DirectoryData(
        paragraphs: [
          for (final e in course.querySelectorAll(
            '.summary,.teachers li,.coursecat',
          ))
            if (clean(e).isNotEmpty) clean(e),
        ],
      );
    }
    for (final e in doc.querySelectorAll('.category[data-categoryid]')) {
      final id = e.attributes['data-categoryid']!;
      final title = clean(e.querySelector('.categoryname'));
      if (id != item.id && title.isNotEmpty && int.tryParse(id) != null) {
        entries.add(DirectoryItem(DirectoryKind.category, id, title));
      }
    }
    for (final e in courses) {
      final id = e.attributes['data-courseid']!;
      final title = clean(e.querySelector('.coursename'));
      if (title.isEmpty || int.tryParse(id) == null) continue;
      entries.add(
        DirectoryItem(
          DirectoryKind.course,
          id,
          title,
          subtitle: clean(e.querySelector('.coursecat a')),
        ),
      );
    }
    if (entries.isEmpty &&
        doc.querySelector('#page-course-search,#page-course-index-category') ==
            null) {
      throw const FormatException();
    }
    final more = doc
        .querySelectorAll('a.page-link[href]')
        .any(
          (a) =>
              Uri.tryParse(a.attributes['href']!)?.queryParameters['page'] ==
              '${page + 1}',
        );
    return DirectoryData(rows: entries, more: more);
  }
}
