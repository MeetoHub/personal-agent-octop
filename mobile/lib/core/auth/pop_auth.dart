import 'dart:convert';
import 'dart:math';

class PopAuth {
  static const headerTimestamp = 'X-Octop-Timestamp';
  static const headerNonce = 'X-Octop-Nonce';
  static const headerSignature = 'X-Octop-Signature';

  static const appKeyPrefix = 'octop_ak_';
  static const _nonceBytes = 18;
  static final Random _random = Random.secure();

  static bool isAppKey(String token) => token.startsWith(appKeyPrefix);

  static String canonical(
    String method,
    String pathWithQuery,
    int timestampSeconds,
    String nonce,
  ) =>
      '${method.toUpperCase()}\n$pathWithQuery\n$timestampSeconds\n$nonce';

  /// base64url（无填充）随机串，18 字节 → 24 字符。
  static String newNonce() {
    final bytes = List<int>.generate(_nonceBytes, (_) => _random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static Map<String, String> headerValues(
    int timestampSeconds,
    String nonce,
    String signatureBase64,
  ) =>
      {
        headerTimestamp: '$timestampSeconds',
        headerNonce: nonce,
        headerSignature: signatureBase64,
      };

  /// 空 token 不产生头；JWT 只带 Authorization；`octop_ak_` 追加 PoP 三头。
  static Future<Map<String, String>> authHeaders({
    required String token,
    required String method,
    required String urlOrPath,
    required Future<String> Function(
      String method,
      String pathWithQuery,
      int timestampSeconds,
      String nonce,
    ) sign,
  }) async {
    if (token.trim().isEmpty) return {};
    final headers = <String, String>{'Authorization': 'Bearer $token'};
    if (!isAppKey(token)) return headers;

    final normalizedMethod = method.toUpperCase();
    final path = pathWithQuery(urlOrPath);
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final nonce = newNonce();
    final signature =
        await sign(normalizedMethod, path, timestamp, nonce);
    headers.addAll(headerValues(timestamp, nonce, signature));
    return headers;
  }

  /// 从绝对 URL（http/https/ws/wss）或相对路径取 PATH_WITH_QUERY，保留原始 query。
  static String pathWithQuery(String urlOrPath) {
    final raw = urlOrPath.trim();
    if (raw.isEmpty) return '/';
    final withoutFragment = raw.split('#').first;
    if (withoutFragment.contains('://')) {
      final uri = Uri.tryParse(withoutFragment);
      if (uri != null) {
        final path = uri.path.isEmpty ? '/' : uri.path;
        final query = uri.query;
        return query.isEmpty ? path : '$path?$query';
      }
    }
    return withoutFragment.startsWith('/') ? withoutFragment : '/$withoutFragment';
  }
}
