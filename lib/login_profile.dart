import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'session_expiry.dart';

const _channel = MethodChannel('antiattendance/batch_login');

/// A named cookie/local-storage partition in the vendored Android WebView.
class BatchLoginSettings extends InAppWebViewSettings {
  BatchLoginSettings(this.profile) : super(supportZoom: true);
  final String profile;
  @override
  Map<String, dynamic> toMap() => {...super.toMap(), 'sessionProfile': profile};
}

class LoginProfile {
  LoginProfile(this.profile);
  LoginProfile.single()
    : profile = 'aa_batch_${DateTime.now().microsecondsSinceEpoch}_0';
  final String profile;
  static Future<bool> supported() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('supported') == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> clear() => _channel.invokeMethod('clear', {'profile': profile});
  Future<String?> session() async {
    final cookie = await _channel.invokeMethod<String>('cookies', {
      'profile': profile,
    });

    return cookie;
  }

  Future<Map<String, int?>> expiry() async {
    var metadata = <String, int?>{};
    try {
      final infos = await _channel.invokeListMethod<String>('cookieInfo', {
        'profile': profile,
      });
      metadata = expiryMetadataFromCookieInfo(infos ?? []);
    } catch (_) {
      /* Older WebViews still support embedded session expiry. */
    }

    return metadata;
  }

  Future<void> dispose() async {
    // Platform views finish destruction after this route's dispose callback.
    for (var attempt = 0; attempt < 5; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      try {
        if (await _channel.invokeMethod<bool>('dispose', {
              'profile': profile,
            }) !=
            true) {
          continue;
        }
        return;
      } catch (_) {}
    }
  }
}
