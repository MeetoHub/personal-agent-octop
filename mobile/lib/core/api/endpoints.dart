class Endpoints {
  static const defaultPort = 8089;

  /// 用户最容易漏 http:// 和端口，这里在入口统一补全。
  static String normalize(String raw) {
    var value = raw.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.isEmpty) return value;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'http://$value';
    }
    final rest = value.substring(value.indexOf('://') + 3);
    if (!rest.contains(':')) {
      value = '$value:$defaultPort';
    }
    return value;
  }
}
