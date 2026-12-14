part of 'moodle_report.dart';

const _maxBytes = 24 * 1024 * 1024;
const _pdf = MethodChannel('antiattendance/course_pdf');

Uri? moodleAttachment(Uri? uri) {
  if (uri == null ||
      !_trusted(uri) ||
      uri.host != _host ||
      !uri.path.startsWith('/pluginfile.php/')) {
    return null;
  }
  if (!RegExp(r'^/pluginfile\.php/[1-9]\d*/(mod_[a-z]+|course)/')
      .hasMatch(uri.path)) {
    return null;
  }
  if (uri.pathSegments.any(
    (s) => s == '..' || s.contains('/') || s.contains('\\'),
  )) {
    return null;
  }
  return Uri.https(_host, '/${uri.pathSegments.join('/')}');
}

enum CourseFileKind { pdf, image }

CourseFileKind? courseFileKind(List<int> data) {
  bool prefix(List<int> bytes) =>
      data.length >= bytes.length &&
      bytes.asMap().entries.every((p) => data[p.key] == p.value);
  if (prefix('%PDF-'.codeUnits)) return CourseFileKind.pdf;
  if (prefix([137, 80, 78, 71, 13, 10, 26, 10]) ||
      prefix([255, 216, 255]) ||
      prefix('GIF89a'.codeUnits) ||
      prefix('GIF87a'.codeUnits) ||
      (prefix('RIFF'.codeUnits) &&
          data.length >= 12 &&
          String.fromCharCodes(data, 8, 12) == 'WEBP')) {
    return CourseFileKind.image;
  }
  return null;
}

Future<Uint8List> readCourseFile(
  http.Client client,
  Uri start,
  Future<String> Function(Uri) session,
) async {
  final resource = _readLink(start.toString(), section: false);
  Uri? current = start.path == '/mod/resource/view.php'
      ? resource
      : moodleAttachment(start);
  for (int step = 0; step < 4 && current != null; step++) {
    final uri = current;
    final cookie = await session(uri);
    final request = http.Request('GET', uri)..followRedirects = false;
    if (cookie.isNotEmpty) request.headers['cookie'] = cookie;
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 20));
    if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
      await response.stream.listen((_) {}).cancel();
      final location = response.headers['location'];
      if (location == null) throw const FormatException();
      current = moodleAttachment(uri.resolve(location));
      continue;
    }
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) > _maxBytes) {
      await response.stream.listen((_) {}).cancel();
      throw const FormatException();
    }
    final bytes = BytesBuilder(copy: false);
    await for (final part in response.stream.timeout(
      const Duration(seconds: 20),
    )) {
      if (bytes.length + part.length > _maxBytes) throw const FormatException();
      bytes.add(part);
    }
    final data = bytes.takeBytes();
    if (courseFileKind(data) != null) return data;
    if (uri.path != '/mod/resource/view.php' || data.length > 2000000) {
      throw const FormatException();
    }
    final doc = parseFragment(utf8.decode(data, allowMalformed: true));
    current = null;
    for (final node in doc.querySelectorAll(
      '#region-main object[data],#region-main iframe[src],#region-main .resourceworkaround a[href],#region-main .resourcecontent img[src]',
    )) {
      final path =
          node.attributes['data'] ??
          node.attributes['src'] ??
          node.attributes['href'];
      if (path != null) current = moodleAttachment(uri.resolve(path));
      if (current != null) break;
    }
  }
  throw const FormatException();
}

Future<String> _moodleCookies(Uri uri) async {
  final cookies = await CookieManager.instance().getCookies(
    url: WebUri(uri.toString()),
  );
  return cookies
      .where((c) => c.name.startsWith('MoodleSession') && c.value is String)
      .map((c) => '${c.name}=${c.value}')
      .join('; ');
}

class _FileView extends StatefulWidget {
  const _FileView(this.uri, this.title);
  final Uri uri;
  final String title;
  @override
  State<_FileView> createState() => _FileState();
}

class _FileState extends State<_FileView> {
  http.Client? client;
  int? id;
  int page = 0, count = 1;
  bool failed = false, busy = false;
  ResizeImage? image;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> close(int handle) async {
    try {
      await _pdf.invokeMethod<void>('close', {'id': handle});
    } on PlatformException {
      /* Engine detached. */
    }
  }

  @override
  void dispose() {
    client?.close();
    if (id case final handle?) unawaited(close(handle));
    image?.evict();
    super.dispose();
  }

  Future<void> load([int index = 0]) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      Uint8List? bytes;
      if (id == null) {
        final transport = http.Client();
        client = transport;
        try {
          bytes = await readCourseFile(transport, widget.uri, _moodleCookies);
        } finally {
          transport.close();
          client = null;
        }
        if (!mounted) return;
        if (courseFileKind(bytes) == CourseFileKind.pdf) {
          final info = await _pdf.invokeMapMethod<String, int>('open', {
            'bytes': bytes,
          });
          final handle = info!['id']!;
          if (!mounted) {
            await close(handle);
            return;
          }
          id = handle;
          count = info['count']!;
        }
      }
      if (id != null) {
        bytes = await _pdf.invokeMethod<Uint8List>('render', {
          'id': id,
          'page': index,
        });
      }
      if (!mounted) return;
      image?.evict();
      image = ResizeImage(
        MemoryImage(bytes!),
        width: 2200,
        height: 2600,
        policy: ResizeImagePolicy.fit,
      );
      page = index;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                context,
                'Не удалось открыть файл. Доступны PDF и изображения до 24 МБ.',
                'Could not open file. Preview supports PDFs and images up to 24 MB.',
              ),
              textAlign: TextAlign.center,
            ),
            CampusButton.text(
              onPressed: () => load(page),
              child: Text(tr(context, 'Повторить', 'Retry')),
            ),
          ],
        ),
      ),
    );
    return CampusScaffold(
      appBar: CampusAppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Expanded(
            child: busy
                ? const Center(child: CampusProgress.compact())
                : failed || image == null
                ? error
                : InteractiveViewer(
                    key: ValueKey(page),
                    maxScale: 6,
                    child: Image(
                      image: image!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => error,
                    ),
                  ),
          ),
          if (count > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: tr(context, 'Предыдущая страница', 'Previous page'),
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: busy || page == 0 ? null : () => load(page - 1),
                ),
                Semantics(
                  liveRegion: true,
                  child: Text('${page + 1} / $count'),
                ),
                IconButton(
                  tooltip: tr(context, 'Следующая страница', 'Next page'),
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: busy || page + 1 >= count
                      ? null
                      : () => load(page + 1),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

List<Uri> activityFiles(List<dynamic> entries) => {
  for (final value in entries.whereType<String>())
    if (moodleAttachment(Uri.tryParse(value)) case final uri?)
      if (RegExp(
        r'\.(pdf|jpg|jpeg|png|gif|webp)$',
        caseSensitive: false,
      ).hasMatch(uri.pathSegments.last))
        uri,
}.toList();
