import 'package:flutter/services.dart';

import 'enrollment.dart';

class DeviceKeyUnavailable implements Exception {
  DeviceKeyUnavailable(this.message);

  final String message;

  @override
  String toString() => 'DeviceKeyUnavailable: $message';
}

class TokenSnapshot {
  const TokenSnapshot({
    required this.appKey,
    required this.keyId,
    required this.endpoint,
    required this.deviceInfo,
    required this.bridgeToken,
    required this.bridgeEnabled,
  });

  final String appKey;
  final String keyId;
  final String endpoint;
  final String deviceInfo;
  final String bridgeToken;
  final bool bridgeEnabled;

  bool get hasAppKey => appKey.trim().isNotEmpty;
}

/// 设备密钥与凭据全部留在原生 Keystore / EncryptedSharedPreferences；
/// Dart 只请求「帮我签这段」，不接触私钥。
class NativeAuth {
  static const _channel = MethodChannel('octop/native');

  static Future<String> publicKeyDerBase64() async {
    try {
      return await _channel.invokeMethod<String>('deviceKey.publicKey') ?? '';
    } on PlatformException catch (e) {
      throw DeviceKeyUnavailable(e.message ?? '设备密钥不可用');
    }
  }

  static Future<String> sign(String text) async {
    try {
      return await _channel.invokeMethod<String>(
            'deviceKey.sign',
            {'text': text},
          ) ??
          '';
    } on PlatformException catch (e) {
      throw DeviceKeyUnavailable(e.message ?? '设备签名失败');
    }
  }

  static Future<String> signRequest({
    required String method,
    required String pathWithQuery,
    required int timestampSeconds,
    required String nonce,
  }) async {
    try {
      return await _channel.invokeMethod<String>('deviceKey.signRequest', {
            'method': method,
            'pathWithQuery': pathWithQuery,
            'timestamp': timestampSeconds,
            'nonce': nonce,
          }) ??
          '';
    } on PlatformException catch (e) {
      throw DeviceKeyUnavailable(e.message ?? '设备签名失败');
    }
  }

  static Future<TokenSnapshot> snapshot() async {
    final value = await _channel.invokeMapMethod<String, Object?>(
          'token.snapshot',
        ) ??
        const {};
    return TokenSnapshot(
      appKey: '${value['appKey'] ?? ''}',
      keyId: '${value['keyId'] ?? ''}',
      endpoint: '${value['endpoint'] ?? ''}',
      deviceInfo: '${value['deviceInfo'] ?? ''}',
      bridgeToken: '${value['bridgeToken'] ?? ''}',
      bridgeEnabled: value['bridgeEnabled'] == true,
    );
  }

  static Future<void> saveAppKey({
    required String appKey,
    required String keyId,
    required String baseUrl,
    required String deviceInfo,
  }) =>
      _channel.invokeMethod<void>('token.saveAppKey', {
        'appKey': appKey,
        'keyId': keyId,
        'baseUrl': baseUrl,
        'deviceInfo': deviceInfo,
      });

  static Future<void> setEndpoint(String endpoint) =>
      _channel.invokeMethod<void>('token.setEndpoint', {'endpoint': endpoint});

  static Future<void> clearAppKey() =>
      _channel.invokeMethod<void>('token.clearAppKey');

  static Future<DeviceInfo> deviceInfo() async {
    final value = await _channel.invokeMapMethod<String, Object?>(
          'platform.deviceInfo',
        ) ??
        const {};
    return DeviceInfo(
      name: '${value['name'] ?? ''}',
      model: '${value['model'] ?? ''}',
      manufacturer: '${value['manufacturer'] ?? ''}',
      os: '${value['os'] ?? ''}',
      sdk: int.tryParse('${value['sdk'] ?? 0}') ?? 0,
    );
  }
}
