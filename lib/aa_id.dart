import 'academic_cache.dart';
import 'quick_pass.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';

import 'package:http/http.dart' as http;

import 'server_schedule_cache.dart';

/// AA ID runs next to the session server, behind its Nginx at `/id`.
const defaultAaIdUrl = 'https://aaid.ytc-srv.org';

class AaIdException implements Exception {
  const AaIdException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class AaIdSession {
  const AaIdSession({
    required this.accessToken,
    required this.accessExpiresAt,
    required this.refreshToken,
    required this.sessionId,
    required this.userId,
    this.groupId,
    this.groupName,
    this.linked = true,
  });

  final String accessToken;
  final DateTime accessExpiresAt;
  final String refreshToken;
  final String sessionId;
  final String userId;
  final int? groupId;
  final String? groupName;
  final bool linked;

  factory AaIdSession.fromServer(Map<String, dynamic> data) {
    final user = data['user'];
    final expires = data['access_expires_at'];
    if (data['access_token'] is! String ||
        data['refresh_token'] is! String ||
        data['session_id'] is! String ||
        expires is! num ||
        user is! Map<String, dynamic> ||
        user['id'] is! String) {
      throw const FormatException('Invalid AA ID response.');
    }
    return AaIdSession(
      accessToken: data['access_token'] as String,
      accessExpiresAt: DateTime.fromMillisecondsSinceEpoch(
        (expires * 1000).round(),
        isUtc: true,
      ),
      refreshToken: data['refresh_token'] as String,
      sessionId: data['session_id'] as String,
      userId: user['id'] as String,
      groupId: user['group_id'] is int ? user['group_id'] as int : null,
      linked: data['linked'] != false,
      groupName: user['group_name'] is String
          ? user['group_name'] as String
          : null,
    );
  }

  Map<String, dynamic> toServerJson() => {
    'access_token': accessToken,
    'access_expires_at': accessExpiresAt.millisecondsSinceEpoch / 1000,
    'refresh_token': refreshToken,
    'session_id': sessionId,
    'linked': linked,
    'user': {'id': userId, 'group_id': groupId, 'group_name': groupName},
  };
}

class AaIdDevice {
  const AaIdDevice({
    required this.id,
    required this.device,
    required this.lastUsed,
    required this.current,
  });
  final String id;
  final String device;
  final DateTime lastUsed;
  final bool current;
}

class AaIdClient {
  AaIdClient(String address, {http.Client? client})
    : base = validateAddress(address),
      _http = client ?? http.Client();
  final Uri base;
  final http.Client _http;

  /// AA ID may live under a path (`https://host/id`), unlike the session server.
  static Uri validateAddress(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('Use an HTTP(S) AA ID address.');
    }
    return uri.replace(
      path: uri.path.endsWith('/') ? uri.path : '${uri.path}/',
    );
  }

  Future<Map<String, dynamic>> _json(
    String path, {
    String method = 'GET',
    Object? body,
    String? accessToken,
    String? loginToken,
  }) async {
    final request = http.Request(method, base.resolve(path))
      ..followRedirects = false
      ..headers.addAll({
        'content-type': 'application/json',
        'user-agent': 'AntiAttendance/${deviceName()}',
        'x-login-token': ?loginToken,
        'authorization': ?(accessToken == null ? null : 'Bearer $accessToken'),
      });
    if (body != null) request.body = jsonEncode(body);
    const timeout = Duration(seconds: 20);
    final response = await _http.send(request).timeout(timeout);
    final bytes = BytesBuilder(copy: false);
    await for (final part in response.stream.timeout(timeout)) {
      if (part.length + bytes.length > 256 * 1024) {
        throw const AaIdException('AA ID response is too large.');
      }
      bytes.add(part);
    }
    if (response.statusCode != 200) {
      // A proxy sign-in page or network filter is not an AA ID revocation.
      if (path == 'v1/auth/refresh' &&
          (response.statusCode == 401 || response.statusCode == 403)) {
        final body = jsonDecode(utf8.decode(bytes.takeBytes()));
        if (body is! Map || body['detail'] is! String) {
          throw const AaIdException(
            'Unexpected response while refreshing AA ID.',
          );
        }
      }
      throw AaIdException(
        'AA ID returned HTTP ${response.statusCode}.',
        status: response.statusCode,
      );
    }
    final result = jsonDecode(utf8.decode(bytes.takeBytes()));
    if (result is! Map<String, dynamic>) {
      throw const FormatException('Invalid AA ID response.');
    }
    return result;
  }

  Future<Map<String, dynamic>> startLogin() =>
      _json('v1/auth/logins', method: 'POST');

  Future<Map<String, dynamic>> loginState(String id, String token) =>
      _json('v1/auth/logins/${Uri.encodeComponent(id)}', loginToken: token);

  Future<AaIdSession> claimLogin(String id, String token) async =>
      AaIdSession.fromServer(
        await _json(
          'v1/auth/logins/${Uri.encodeComponent(id)}/claim',
          method: 'POST',
          loginToken: token,
        ),
      );

  /// Proves MIREA ownership with a fresh Pulse session. AA ID asks Pulse who the
  /// session belongs to and drops the cookie; it is never stored there.
  Future<AaIdSession> signInWithPulse(String cookie, {String? device}) async =>
      AaIdSession.fromServer(
        await _json(
          'v1/auth/mirea',
          method: 'POST',
          body: {'pulse_cookie': cookie, 'device': device ?? deviceName()},
        ),
      );

  Future<Map<String, dynamic>> profile(String accessToken) =>
      _json('web/me', accessToken: accessToken);
  Future<Map<String, dynamic>> setUsername(
    String accessToken,
    String username,
  ) => _json(
    'web/username',
    method: 'PUT',
    accessToken: accessToken,
    body: {'username': username},
  );

  Future<AaIdSession> refresh(String refreshToken) async =>
      AaIdSession.fromServer(
        await _json(
          'v1/auth/refresh',
          method: 'POST',
          body: {'refresh_token': refreshToken},
        ),
      );

  Future<void> logout(String accessToken) =>
      _json('v1/auth/logout', method: 'POST', accessToken: accessToken);

  Future<List<AaIdDevice>> devices(String accessToken) async {
    final result = await _json('v1/me/sessions', accessToken: accessToken);
    final rows = result['sessions'];
    if (rows is! List) throw const FormatException('Invalid AA ID response.');
    return [
      for (final row in rows)
        if (row is Map<String, dynamic> &&
            row['id'] is String &&
            row['last_used'] is num)
          AaIdDevice(
            id: row['id'] as String,
            device: row['device'] as String? ?? '',
            lastUsed: DateTime.fromMillisecondsSinceEpoch(
              ((row['last_used'] as num) * 1000).round(),
            ),
            current: row['current'] == true,
          ),
    ];
  }

  Future<void> revoke(String accessToken, String sessionId) => _json(
    'v1/me/sessions/${Uri.encodeComponent(sessionId)}',
    method: 'DELETE',
    accessToken: accessToken,
  );

  void close() => _http.close();

  static String deviceName() {
    try {
      return switch (Platform.operatingSystem) {
        'android' => 'Android',
        'ios' => 'iPhone',
        final other => other,
      };
    } catch (_) {
      return 'Phone';
    }
  }
}

/// The signed-in AA ID of this phone. Nothing else in the app works without it.
abstract final class AaId {
  static const _storage = FlutterSecureStorage();
  static const _sessionKey = 'aa_id_session_v1';
  static const _urlKey = 'aa_id_url_v1';
  static AaIdSession? session;
  static String url = defaultAaIdUrl;
  static http.Client Function() httpClient = http.Client.new;
  static Future<void>? _loading;
  static Future<String>? _refreshing;
  static AaIdSession? _refreshSession;
  static final _changes = StreamController<void>.broadcast();
  static Stream<void> get changes => _changes.stream;
  static bool get signedIn => session != null;

  static Future<void> initialize() => _loading ??= _restore();

  static Future<void> _restore() async {
    url = await _storage.read(key: _urlKey) ?? defaultAaIdUrl;
    if (Uri.tryParse(url)?.host == 'aa.yellowteacrew.ru') {
      url = defaultAaIdUrl;
      await _storage.write(key: _urlKey, value: url);
    }
    final saved = await _storage.read(key: _sessionKey);
    if (saved == null) return;
    try {
      session = AaIdSession.fromServer(
        jsonDecode(saved) as Map<String, dynamic>,
      );
    } catch (_) {
      await _storage.delete(key: _sessionKey);
    }
  }

  static AaIdClient client([String? address]) =>
      AaIdClient(address ?? url, client: httpClient());

  static Future<void> signIn(String address, String pulseCookie) async {
    final api = client(address);
    try {
      final result = await api.signInWithPulse(pulseCookie);
      url = api.base.toString();
      await _storage.write(key: _urlKey, value: url);
      await _save(result);
    } finally {
      api.close();
    }
  }

  static Future<void> acceptLogin(String address, AaIdSession grant) async {
    if (session?.userId != grant.userId) await QuickPass.choose(null);
    url = AaIdClient.validateAddress(address).toString();
    await _storage.write(key: _urlKey, value: url);
    await _save(grant);
  }

  static Future<void> _save(AaIdSession value) async {
    if (session?.sessionId != value.sessionId ||
        session?.userId != value.userId) {
      await AcademicCache.clear();
    }
    session = value;
    await _storage.write(
      key: _sessionKey,
      value: jsonEncode(value.toServerJson()),
    );
    _changes.add(null);
  }

  /// A valid access token, refreshed shortly before it expires. Throws
  /// [AaIdException] with status 401 after the session ends elsewhere (device
  /// limit, revocation, a copied refresh token); the app then asks to sign in.
  static Future<String> accessToken() async {
    await initialize();
    final current = session;
    if (current == null) {
      throw const AaIdException('Sign in to AA ID.', status: 401);
    }
    if (current.accessExpiresAt.isAfter(
      DateTime.now().add(const Duration(seconds: 60)),
    )) {
      return current.accessToken;
    }
    return _refreshFor(current);
  }

  static Future<String> refreshAccessToken() async {
    await initialize();
    final current = session;
    if (current == null) {
      throw const AaIdException('Sign in to AA ID.', status: 401);
    }
    return _refreshFor(current);
  }

  static Future<String> _refreshFor(AaIdSession current) {
    if (identical(_refreshSession, current) && _refreshing != null) {
      return _refreshing!;
    }
    late final Future<String> work;
    work = _refresh(current).whenComplete(() {
      if (identical(_refreshing, work)) {
        _refreshing = null;
        _refreshSession = null;
      }
    });
    _refreshSession = current;
    return _refreshing = work;
  }

  static const _rotation = MethodChannel('antiattendance/session_rotation');

  static Future<AaIdSession?> _persisted() async {
    final raw = await _storage.read(key: _sessionKey);
    if (raw == null) return null;
    return AaIdSession.fromServer(jsonDecode(raw) as Map<String, dynamic>);
  }

  static Future<String> _refresh(AaIdSession current) async {
    var locked = false;
    try {
      // The alert worker and widget each have a separate Dart isolate.
      // Reading before acquiring would allow two engines to reuse one token.
      if (Platform.isAndroid) {
        locked = await _rotation.invokeMethod<bool>('acquire') == true;
        if (!locked) throw const AaIdException('Session busy.');
      }
      final saved = await _persisted();
      if (!identical(session, current) ||
          saved == null ||
          saved.sessionId != current.sessionId ||
          saved.userId != current.userId) {
        if (identical(session, current)) {
          session = null;
          _changes.add(null);
        }
        throw const AaIdException('Session changed.', status: 401);
      }
      if (saved.refreshToken != current.refreshToken) {
        session = saved;
        _changes.add(null);
        if (saved.accessExpiresAt.isAfter(
          DateTime.now().add(const Duration(seconds: 60)),
        )) {
          return saved.accessToken;
        }
      }
      return await _rotate(session!);
    } finally {
      if (locked) await _rotation.invokeMethod<void>('release');
    }
  }

  static Future<String> _rotate(AaIdSession current) async {
    final api = client();
    try {
      final next = await api.refresh(current.refreshToken);
      final saved = await _persisted();
      if (!identical(session, current) ||
          saved?.refreshToken != current.refreshToken) {
        throw const AaIdException(
          'Session changed. Sign in again.',
          status: 401,
        );
      }
      await _save(next);
      return next.accessToken;
    } on AaIdException catch (error) {
      if ((error.status == 401 || error.status == 403) &&
          (await _persisted())?.refreshToken == current.refreshToken &&
          identical(session, current)) {
        await _forget(expired: true);
      }
      rethrow;
    } finally {
      api.close();
    }
  }

  /// Called when a service rejects the token as no longer valid.
  static Future<void> rejected({String? authorization}) async {
    final current = session;
    if (current == null) return;
    if (authorization != null &&
        authorization != 'Bearer ${current.accessToken}') {
      return;
    }
    // An access token can be rejected after revocation; refreshing tells which.
    try {
      await _refreshFor(current);
    } catch (_) {
      // _refresh signs out on a definitive rejection.
    }
  }

  static Future<List<AaIdDevice>> devices() async {
    final token = await accessToken();
    final api = client();
    try {
      return await api.devices(token);
    } finally {
      api.close();
    }
  }

  static Future<void> revoke(String sessionId) async {
    final token = await accessToken();
    final api = client();
    try {
      await api.revoke(token, sessionId);
    } finally {
      api.close();
    }
  }

  static Future<void> signOut() async {
    final current = session;
    await _forget();
    if (current != null) {
      final api = client();
      try {
        await api.logout(current.accessToken);
      } catch (_) {
        // Signing out locally must work offline too.
      } finally {
        api.close();
      }
    }
  }

  static Future<void> _forget({bool expired = false}) async {
    session = null;
    await AcademicCache.clear();
    await QuickPass.clear();
    _refreshing = null;
    _refreshSession = null;
    await _storage.delete(key: _sessionKey);
    // Derived copies must not outlive sign-out, including scheduled notices.
    try {
      await const MethodChannel('antiattendance/study_summary')
          .invokeMethod<void>('reset', {'expired': expired});
    } catch (_) {
      /* Unavailable on platforms without the native scheduler. */
    }
    try {
      await ServerScheduleCache().clearAll();
    } catch (_) {}
    _changes.add(null);
  }

  /// Test hook.
  static void reset() {
    session = null;
    url = defaultAaIdUrl;
    _loading = null;
    _refreshing = null;
    _refreshSession = null;
    httpClient = http.Client.new;
  }
}
