import 'package:dio/dio.dart';

import '../auth/auth_failure.dart';
import '../auth/native_auth.dart';
import '../auth/pop_auth.dart';
import 'endpoints.dart';

class OctopResponse {
  const OctopResponse(this.code, this.body);

  final int code;
  final String body;

  bool get ok => code >= 200 && code <= 299;
}

/// 与 NAS 上 Octop 本体通信。鉴权：Bearer +（app_key 时）逐请求 PoP。
class OctopClient {
  OctopClient({
    String baseUrl = defaultBaseUrl,
    String token = '',
    this.onKeyInvalid,
  })  : _baseUrl = Endpoints.normalize(baseUrl),
        _token = token;

  static const defaultBaseUrl = 'http://192.168.1.100:8089';

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      responseType: ResponseType.plain,
      validateStatus: (_) => true,
    ),
  );

  String _baseUrl;
  String _token;
  void Function()? onKeyInvalid;

  String get baseUrl => _baseUrl;
  String get token => _token;

  void updateEndpoint(String url, String token) {
    _baseUrl = Endpoints.normalize(url);
    _token = token;
  }

  void setToken(String token) => _token = token;

  /// WS 握手头：Authorization +（app_key 时）PoP。
  Future<Map<String, String>> authHeaders({
    required String method,
    required String urlOrPath,
  }) =>
      PopAuth.authHeaders(
        token: _token,
        method: method,
        urlOrPath: urlOrPath,
        sign: (m, path, ts, nonce) => NativeAuth.signRequest(
          method: m,
          pathWithQuery: path,
          timestampSeconds: ts,
          nonce: nonce,
        ),
      );

  Future<OctopResponse> request(
    String method,
    String path, {
    Object? body,
  }) async {
    final full = '$_baseUrl$path';
    try {
      final headers = <String, Object?>{
        'Accept': 'application/json',
      };
      try {
        headers.addAll(await authHeaders(method: method, urlOrPath: full));
      } on DeviceKeyUnavailable catch (e) {
        return OctopResponse(-1, '设备密钥不可用：${e.message}');
      }

      final response = await _dio.request<String>(
        full,
        data: body,
        options: Options(
          method: method,
          headers: headers,
          contentType: body == null ? null : Headers.jsonContentType,
        ),
      );

      final code = response.statusCode ?? -1;
      final text = response.data ?? '';
      if (AuthFailure.shouldInvalidateKey(
        httpCode: code,
        hasAppKey: _token.trim().isNotEmpty,
        path: path,
      )) {
        onKeyInvalid?.call();
      }
      return OctopResponse(code, text);
    } on DioException catch (e) {
      final message = switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          '连接超时，请检查 NAS 是否在线',
        _ => e.message ?? e.error?.toString() ?? '网络错误',
      };
      return OctopResponse(-1, message);
    } catch (e) {
      return OctopResponse(-1, e.toString());
    }
  }

  Future<OctopResponse> get(String path) => request('GET', path);

  Future<OctopResponse> post(String path, [Object? body]) =>
      request('POST', path, body: body);

  Future<OctopResponse> put(String path, [Object? body]) =>
      request('PUT', path, body: body);

  Future<OctopResponse> patch(String path, [Object? body]) =>
      request('PATCH', path, body: body);

  Future<OctopResponse> delete(String path) => request('DELETE', path);

  /// 带鉴权下载图片/附件。
  Future<List<int>?> bytes(String path) async {
    final full = path.startsWith('http') ? path : '$_baseUrl$path';
    try {
      final headers = <String, Object?>{
        'Accept': '*/*',
      };
      headers.addAll(await authHeaders(method: 'GET', urlOrPath: full));
      final response = await _dio.get<List<int>>(
        full,
        options: Options(
          responseType: ResponseType.bytes,
          headers: headers,
          validateStatus: (_) => true,
        ),
      );
      if ((response.statusCode ?? 0) < 200 ||
          (response.statusCode ?? 0) >= 300) {
        return null;
      }
      return response.data;
    } catch (_) {
      return null;
    }
  }
}
