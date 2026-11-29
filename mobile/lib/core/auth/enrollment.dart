import 'dart:convert';

class DeviceInfo {
  const DeviceInfo({
    required this.name,
    required this.model,
    required this.manufacturer,
    required this.os,
    required this.sdk,
  });

  final String name;
  final String model;
  final String manufacturer;
  final String os;
  final int sdk;

  Map<String, Object?> toJson() => {
        'name': name,
        'model': model,
        'manufacturer': manufacturer,
        'os': os,
        'sdk': sdk,
      };

  String encode() => jsonEncode(toJson());
}

class PastedEnrollment {
  const PastedEnrollment({this.baseUrl, required this.code});

  final String? baseUrl;
  final String code;
}

class EnrollResult {
  const EnrollResult({
    required this.keyId,
    required this.appKey,
    required this.keyPrefix,
    required this.scopes,
    this.expiresAt,
  });

  final String keyId;
  final String appKey;
  final String keyPrefix;
  final List<String> scopes;
  final String? expiresAt;
}

class Enrollment {
  static const enrollPath = '/api/app-keys/enroll';

  /// 普通文本 → 整串就是 code；`{"v":1,"base_url":"...","code":"..."}` → 同时取地址。
  /// 看起来像 JSON 但解析失败时返回 null。
  static PastedEnrollment? parsePaste(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (!text.startsWith('{')) {
      return PastedEnrollment(code: text);
    }
    try {
      final value = jsonDecode(text);
      if (value is! Map) return null;
      final version = value.containsKey('v')
          ? int.tryParse('${value['v']}') ?? -1
          : 1;
      if (version != 1) return null;
      final code = '${value['code'] ?? ''}'.trim();
      if (code.isEmpty) return null;
      final base = '${value['base_url'] ?? ''}'.trim();
      return PastedEnrollment(
        baseUrl: base.isEmpty ? null : base,
        code: code,
      );
    } catch (_) {
      return null;
    }
  }

  static Map<String, Object?> buildEnrollBody({
    required String code,
    required String devicePubkey,
    required String deviceSignature,
    required DeviceInfo deviceInfo,
  }) =>
      {
        'code': code,
        'device_pubkey': devicePubkey,
        'device_signature': deviceSignature,
        'device_info': deviceInfo.toJson(),
      };

  static EnrollResult? parseEnrollResponse(String body) {
    try {
      final value = jsonDecode(body);
      if (value is! Map) return null;
      final keyId = '${value['key_id'] ?? ''}'.trim();
      final appKey = '${value['app_key'] ?? ''}'.trim();
      if (keyId.isEmpty || appKey.isEmpty) return null;
      final expires = value['expires_at'];
      final expiresText = expires?.toString();
      return EnrollResult(
        keyId: keyId,
        appKey: appKey,
        keyPrefix: '${value['key_prefix'] ?? ''}'.trim(),
        scopes: _parseScopes(value['scopes']),
        expiresAt: (expiresText == null ||
                expiresText.isEmpty ||
                expiresText == 'null')
            ? null
            : expiresText,
      );
    } catch (_) {
      return null;
    }
  }

  static List<String> _parseScopes(Object? value) {
    if (value is List) {
      return value
          .map((e) => '$e'.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    if (value is String) {
      return value
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  static String enrollErrorMessage(int httpCode, String? body) {
    final server = _serverMessage(body);
    switch (httpCode) {
      case 400:
      case 401:
      case 410:
        return server ?? '激活码无效或已过期，请在网页端重新生成';
      case 403:
        return server ?? '该激活码没有权限激活设备';
      case 404:
        return 'NAS 版本过旧，没有设备激活接口，请先升级服务端';
      case 409:
        return server ?? '该激活码已被使用，请重新生成';
      case 422:
        return server ?? '激活信息格式不正确';
      case 429:
        return server ?? '请求过于频繁，请稍后再试';
      case -1:
        return '连不上 NAS，请检查地址、网络或节点小宝是否在线';
      default:
        if (httpCode >= 500 && httpCode <= 599) {
          return server ?? 'NAS 服务异常（$httpCode），请稍后再试';
        }
        return server ?? '激活失败（HTTP $httpCode）';
    }
  }

  static String? _serverMessage(String? body) {
    if (body == null || body.trim().isEmpty) return null;
    try {
      final value = jsonDecode(body);
      if (value is! Map) return null;
      final error = value['error'];
      if (error is Map) {
        final message = '${error['message'] ?? ''}';
        if (message.isNotEmpty && message != 'null') return message;
      }
      final detail = '${value['detail'] ?? ''}';
      if (detail.isNotEmpty && detail != 'null') return detail;
      return null;
    } catch (_) {
      return null;
    }
  }
}
