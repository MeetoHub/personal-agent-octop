import 'package:flutter/services.dart';

class NativePip {
  static const _channel = MethodChannel('octop/native');

  static Future<int?> textureId() =>
      _channel.invokeMethod<int>('pip.texture');

  static Future<void> release() => _channel.invokeMethod<void>('pip.release');

  static Future<void> tap(double x, double y) =>
      _channel.invokeMethod<void>('pip.input', {
        'type': 'tap',
        'x': x,
        'y': y,
      });

  static Future<void> swipe(
    List<({double x, double y})> points,
    int durationMs,
  ) =>
      _channel.invokeMethod<void>('pip.input', {
        'type': 'swipe',
        'points': [
          for (final p in points) {'x': p.x, 'y': p.y},
        ],
        'duration': durationMs,
      });

  static Future<void> back() =>
      _channel.invokeMethod<void>('pip.input', {'type': 'back'});
}
