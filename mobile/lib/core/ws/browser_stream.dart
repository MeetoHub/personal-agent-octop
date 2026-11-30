import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/native_auth.dart';

/// 服务端 /json/list 里的一个标签页。
class BrowserTab {
  const BrowserTab({
    required this.id,
    required this.title,
    required this.url,
    required this.active,
  });

  final String id;
  final String title;
  final String url;
  final bool active;
}

/// 浏览器实时画面：连 `/api/browser-stream/ws`，把服务端 JPEG 帧原样交给回调。
///
/// 服务端默认推 12fps；手机浮窗只保留约 4fps，避免解码和内存压力。
/// 这里只做 base64 解码，不依赖 Flutter，也不做图片解码——渲染层自己处理。
class BrowserStreamClient {
  BrowserStreamClient({
    required this._urlProvider,
    required this._onFrame,
    required this._onTabs,
    required this._onUrl,
    required this._onStatus,
    required this._onError,
    this._headersProvider,
  });

  static const _normalCode = 1000;
  static const _minFrameGapMs = 240;

  /// Android Base64.DEFAULT 会忽略空白；Dart 的 normalize 不会，先手动去掉。
  static final _whitespace = RegExp(r'\s+');
  static const _desktopWidth = 1280;
  static const _desktopHeight = 800;

  /// OkHttp 的 pingInterval(20s)：协议层心跳。
  static const _pingInterval = Duration(seconds: 20);

  /// OkHttp 默认连接超时；IOWebSocketChannel 不传就永远不超时。
  static const _connectTimeout = Duration(seconds: 10);

  final String Function() _urlProvider;
  final void Function(Uint8List frame) _onFrame;
  final void Function(List<BrowserTab> tabs) _onTabs;
  final void Function(String url) _onUrl;
  final void Function(String status) _onStatus;
  final void Function(String? error) _onError;

  /// WS 握手头：Authorization +（app_key 时）PoP；抛异常表示不能安全连接。
  final Future<Map<String, String>> Function()? _headersProvider;

  WebSocketChannel? _socket;
  Timer? _retryTimer;
  bool _connecting = false;
  int _lastFrameAt = 0;
  bool _closedByUs = false;
  int _attempt = 0;

  bool get isOpen => _socket != null;

  Future<void> connect() async {
    if (_socket != null || _connecting) return;
    _closedByUs = false;
    _connecting = true;

    try {
      final url = _urlProvider();
      final headers =
          await _headersProvider?.call() ?? const <String, String>{};
      if (_closedByUs) return;

      final channel = IOWebSocketChannel.connect(
        Uri.parse(url),
        headers: headers,
        pingInterval: _pingInterval,
        connectTimeout: _connectTimeout,
      );
      _socket = channel;
      var opened = false;

      channel.ready.then(
        (_) {
          if (!identical(_socket, channel)) return;
          opened = true;
          _attempt = 0;
          // 重连成功就把上一次的错误清掉，否则界面会一直停在“出错了”。
          _onError(null);
          _onStatus('连接中…');
          // 桌面视口：服务端会把它设成 Chrome 的 device metrics，
          // 用手机尺寸会把 NAS 上的浏览器压成移动版页面。
          _send(
            channel,
            jsonEncode(<String, dynamic>{
              'type': 'start',
              'url': '',
              'width': _desktopWidth,
              'height': _desktopHeight,
              'reuse_session': true,
            }),
          );
        },
        onError: (Object error) {
          _handleFailure(channel, error, opened);
        },
      );

      channel.stream.listen(
        (dynamic data) {
          if (!identical(_socket, channel)) return;
          if (data is String) _handleMessage(data);
        },
        onError: (Object error, StackTrace stackTrace) {
          _handleFailure(channel, error, opened);
        },
        onDone: () {
          if (!identical(_socket, channel)) return;
          _teardown();
          if (!_closedByUs && channel.closeCode != 4001) {
            _scheduleReconnect();
          }
        },
        cancelOnError: false,
      );
    } on DeviceKeyUnavailable catch (e) {
      final message =
          '设备密钥不可用，无法连接浏览器画面：${e.message.isEmpty ? '请重新激活设备' : e.message}';
      _onError(message);
    } catch (e) {
      _onError('浏览器画面地址或鉴权头无效：$e');
    } finally {
      _connecting = false;
    }
  }

  void _handleMessage(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final o = decoded;

    switch (_optString(o, 'type')) {
      case 'status':
        _onStatus(switch (_optString(o, 'status')) {
          'streaming' => '操作中',
          'idle' => '等待操作',
          'error' => '出错了',
          _ => '连接中…',
        });
      case 'error':
        final message = _optString(o, 'message');
        _onError(message.trim().isEmpty ? '浏览器连接失败' : message);
      case 'tabs':
        final arr = _optList(o, 'tabs');
        if (arr == null) return;
        final list = <BrowserTab>[];
        for (final item in arr) {
          if (item is! Map) continue;
          final tab = Map<String, dynamic>.from(item);
          final id = _optString(tab, 'id');
          if (id.trim().isEmpty) continue;
          list.add(
            BrowserTab(
              id: id,
              title: _optString(tab, 'title'),
              url: _optString(tab, 'url'),
              active: _optBool(tab, 'active'),
            ),
          );
        }
        _onTabs(list);
      case 'session_update':
        final url = _optString(o, 'current_url');
        _onUrl(url == 'null' ? '' : url);
      case 'frame':
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - _lastFrameAt < _minFrameGapMs) return;
        _lastFrameAt = now;
        final rawData = _optString(o, 'data');
        if (rawData.trim().isEmpty) return;
        Uint8List bytes;
        try {
          bytes = base64.decode(
            base64.normalize(rawData.replaceAll(_whitespace, '')),
          );
        } catch (_) {
          return;
        }
        _onFrame(bytes);
    }
  }

  void switchTab(String id) {
    final socket = _socket;
    if (socket == null) return;
    _send(
      socket,
      jsonEncode(<String, dynamic>{'type': 'tab_switch', 'tab_id': id}),
    );
  }

  void newTab() {
    final socket = _socket;
    if (socket == null) return;
    _send(socket, '{"type":"tab_new"}');
  }

  void closeTab(String id) {
    final socket = _socket;
    if (socket == null) return;
    _send(
      socket,
      jsonEncode(<String, dynamic>{'type': 'tab_close', 'tab_id': id}),
    );
  }

  void close() {
    _closedByUs = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    final socket = _socket;
    if (socket != null) _send(socket, '{"type":"stop"}');
    _teardown();
  }

  void _send(WebSocketChannel channel, String text) {
    try {
      channel.sink.add(text);
    } catch (_) {
      // 已断开时 ignore；与 Kotlin 的 socket?.send 一致。
    }
  }

  void _handleFailure(WebSocketChannel channel, Object error, bool opened) {
    if (!identical(_socket, channel)) return;
    _teardown();
    // 连接都还没建立就失败（鉴权/网络）时，不要让界面显示一条假的“断开”。
    if (opened) {
      final message = error.toString().trim();
      _onError(message.isEmpty ? '浏览器连接断开' : message);
    }
    if (!_closedByUs) _scheduleReconnect();
  }

  void _teardown() {
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.sink.close(_normalCode);
      } catch (_) {
        // 已经断开时 close 会抛，忽略即可。
      }
    }
  }

  void _scheduleReconnect() {
    _retryTimer?.cancel();
    _attempt++;
    final shift = _attempt > 3 ? 3 : _attempt;
    final waitMs = (1000 << shift).clamp(0, 8000);
    _retryTimer = Timer(Duration(milliseconds: waitMs), () {
      if (!_closedByUs) connect();
    });
  }

  String _optString(Map<String, dynamic> o, String key) {
    final value = o[key];
    if (value == null) return '';
    if (value is String) return value;
    if (value is Map || value is List) return jsonEncode(value);
    return value.toString();
  }

  bool _optBool(Map<String, dynamic> o, String key, [bool fallback = false]) {
    final value = o[key];
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final text = value.toLowerCase();
      if (text == 'true') return true;
      if (text == 'false') return false;
    }
    return fallback;
  }

  List<dynamic>? _optList(Map<String, dynamic> o, String key) {
    final value = o[key];
    return value is List ? value : null;
  }
}
