import 'package:flutter/services.dart';

class VoiceClip {
  const VoiceClip({
    required this.path,
    required this.name,
    required this.durationMs,
    required this.mime,
  });

  final String path;
  final String name;
  final int durationMs;
  final String mime;
}

/// 录音：原生 MediaRecorder 桥，录完交给后端的 /api/voice/stt 转写。
class NativeVoice {
  static const _channel = MethodChannel('octop/media');

  static Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('voice.permission') ?? false;

  static Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('voice.requestPermission') ?? false;

  static Future<bool> start() async =>
      await _channel.invokeMethod<bool>('voice.start') ?? false;

  static Future<VoiceClip?> stop() async {
    final value =
        await _channel.invokeMapMethod<String, Object?>('voice.stop');
    if (value == null) return null;
    return VoiceClip(
      path: '${value['path'] ?? ''}',
      name: '${value['name'] ?? 'voice.m4a'}',
      durationMs: (value['durationMs'] as num?)?.toInt() ?? 0,
      mime: '${value['mime'] ?? 'audio/mp4'}',
    );
  }

  static Future<void> cancel() => _channel.invokeMethod<void>('voice.cancel');
}
