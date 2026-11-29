import 'package:flutter/services.dart';

/// 系统悬浮窗权限：Mika 胶囊和后台操作屏都依赖它。
class NativeOverlay {
  static const _channel = MethodChannel('octop/native');

  static Future<bool> granted() async =>
      await _channel.invokeMethod<bool>('overlay.granted') ?? false;

  static Future<void> openSettings() =>
      _channel.invokeMethod<void>('overlay.openSettings');
}
