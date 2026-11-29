import 'package:flutter/services.dart';

const _channel = MethodChannel('octop/native');

/// 原版切 tab 用的是 5ms 系统震动；通道不可用时退回系统选择反馈。
Future<void> tabHaptic() async {
  try {
    await _channel.invokeMethod<void>('vibrate', {'ms': 5});
  } catch (_) {
    await HapticFeedback.selectionClick();
  }
}
