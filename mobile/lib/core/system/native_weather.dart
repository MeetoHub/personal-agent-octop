import 'package:flutter/services.dart';

class WeatherNow {
  const WeatherNow({
    required this.place,
    required this.tempC,
    required this.text,
    required this.emoji,
    this.highC,
    this.lowC,
  });

  final String place;
  final int tempC;
  final String text;
  final String emoji;
  final int? highC;
  final int? lowC;
}

class WeatherSnapshot {
  const WeatherSnapshot({required this.granted, this.now});

  final bool granted;
  final WeatherNow? now;
}

class NativeWeather {
  static const _channel = MethodChannel('octop/native');

  static Future<WeatherSnapshot> now() async {
    final value = await _channel.invokeMapMethod<String, Object?>(
          'weather.now',
        ) ??
        const {};
    final granted = value['granted'] == true;
    final place = '${value['place'] ?? ''}';
    final text = '${value['text'] ?? ''}';
    final emoji = '${value['emoji'] ?? ''}';
    final hasData = place.isNotEmpty || text.isNotEmpty || emoji.isNotEmpty;
    return WeatherSnapshot(
      granted: granted,
      now: hasData
          ? WeatherNow(
              place: place,
              tempC: _int(value['tempC']),
              text: text,
              emoji: emoji,
              highC: _intOrNull(value['highC']),
              lowC: _intOrNull(value['lowC']),
            )
          : null,
    );
  }

  static Future<bool> request() async {
    final ok = await _channel.invokeMethod<bool>('weather.request');
    return ok ?? false;
  }

  static int _int(Object? value) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0;

  static int? _intOrNull(Object? value) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}');
}
