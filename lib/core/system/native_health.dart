import 'dart:convert';

import 'package:flutter/services.dart';

class HealthStatus {
  const HealthStatus({
    required this.availability,
    required this.granted,
    required this.total,
    required this.usageAccess,
  });

  final String availability;
  final int granted;
  final int total;
  final bool usageAccess;

  bool get available => availability == 'available';
}

class HealthWorkout {
  const HealthWorkout({required this.type, required this.minutes});

  final String type;
  final int minutes;
}

class HealthDay {
  const HealthDay({
    required this.date,
    this.steps,
    this.stepsSource,
    this.sleepMinutes,
    this.heartAvg,
    this.heartMin,
    this.heartMax,
    this.weightKg,
    this.workouts = const [],
  });

  final String date;
  final int? steps;
  final String? stepsSource;
  final int? sleepMinutes;
  final int? heartAvg;
  final int? heartMin;
  final int? heartMax;
  final double? weightKg;
  final List<HealthWorkout> workouts;
}

class HealthStepSource {
  const HealthStepSource({
    required this.packageName,
    required this.model,
    required this.count,
    required this.steps,
    required this.first,
    required this.last,
  });

  final String packageName;
  final String model;
  final int count;
  final int steps;
  final String first;
  final String last;
}

class UsageDay {
  const UsageDay({
    required this.date,
    required this.screenMinutes,
    required this.unlocks,
    required this.lateNightMinutes,
    required this.topApp,
    required this.topAppMinutes,
  });

  final String date;
  final int screenMinutes;
  final int unlocks;
  final int lateNightMinutes;
  final String topApp;
  final int topAppMinutes;
}

class NativeHealth {
  static const _channel = MethodChannel('octop/native');

  static Future<HealthStatus> status() async {
    final value = await _channel.invokeMapMethod<String, Object?>(
          'health.status',
        ) ??
        const {};
    return HealthStatus(
      availability: '${value['availability'] ?? 'unavailable'}',
      granted: _int(value['granted']),
      total: _int(value['total']),
      usageAccess: value['usageAccess'] == true,
    );
  }

  static Future<List<HealthDay>> daily({
    int days = 8,
    bool includeToday = true,
  }) async {
    final body = await _channel.invokeMethod<String>('health.daily', {
      'days': days,
      'includeToday': includeToday,
    });
    return _parseDays(body, health: true)
        .map(
          (o) {
            final heart = o['heart_rate'] is Map
                ? o['heart_rate'] as Map
                : const {};
            return HealthDay(
              date: '${o['date'] ?? ''}',
              steps: _intOrNull(o['steps']),
              stepsSource: _strOrNull(o['steps_source']),
              sleepMinutes: _intOrNull(o['sleep_minutes']),
              heartAvg: _intOrNull(heart['avg']),
              heartMin: _intOrNull(heart['min']),
              heartMax: _intOrNull(heart['max']),
              weightKg: _doubleOrNull(o['weight_kg']),
              workouts: _workouts(o['workouts']),
            );
          },
        )
        .toList(growable: false);
  }

  static Future<List<UsageDay>> usageDaily({
    int days = 8,
    bool includeToday = true,
  }) async {
    final body = await _channel.invokeMethod<String>('usage.daily', {
      'days': days,
      'includeToday': includeToday,
    });
    return _parseDays(body, health: false).map((o) {
      final apps = o['top_apps'];
      Map? top;
      if (apps is List && apps.isNotEmpty && apps.first is Map) {
        top = apps.first as Map;
      }
      return UsageDay(
        date: '${o['date'] ?? ''}',
        screenMinutes: _int(o['screen_on_minutes']),
        unlocks: _int(o['unlock_count']),
        lateNightMinutes: _int(o['late_night_minutes']),
        topApp: '${top?['label'] ?? ''}',
        topAppMinutes: _int(top?['minutes']),
      );
    }).toList(growable: false);
  }

  /// 诊断：Health Connect 里最近 N 天的步数记录按「来源 App + 设备」分组。
  static Future<List<HealthStepSource>> stepSources({int days = 90}) async {
    final body =
        await _channel.invokeMethod<String>('health.stepSources', {'days': days});
    if (body == null || body.trim().isEmpty) return const [];
    final root = jsonDecode(body);
    final data = root is Map ? root['data'] : null;
    final list = data is Map ? data['sources'] : null;
    if (list is! List) return const [];
    final out = <HealthStepSource>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      out.add(
        HealthStepSource(
          packageName: '${raw['package'] ?? ''}',
          model: '${raw['model'] ?? ''}',
          count: _int(raw['count']),
          steps: _int(raw['steps']),
          first: '${raw['first'] ?? ''}',
          last: '${raw['last'] ?? ''}',
        ),
      );
    }
    return out;
  }

  static Future<void> requestPermissions() =>
      _channel.invokeMethod<void>('health.requestPermissions');

  static Future<List<String>> granted() async {
    final list = await _channel.invokeListMethod<String>('health.granted');
    return list ?? const [];
  }

  static Future<void> openSettings() =>
      _channel.invokeMethod<void>('health.openSettings');

  static Future<void> installHealthConnect() =>
      _channel.invokeMethod<void>('health.install');

  static Future<bool> requestActivity() async {
    final ok = await _channel.invokeMethod<bool>('health.requestActivity');
    return ok ?? false;
  }

  static Future<bool> activityGranted() async {
    final ok = await _channel.invokeMethod<bool>('health.activityGranted');
    return ok ?? false;
  }

  static Future<void> openUsageSettings() =>
      _channel.invokeMethod<void>('usage.openSettings');

  static Future<int?> stepsToday() async {
    final value = await _channel.invokeMapMethod<String, Object?>(
      'health.stepsToday',
    );
    return _intOrNull(value?['steps']);
  }

  static List<Map<String, dynamic>> _parseDays(
    String? body, {
    required bool health,
  }) {
    if (body == null || body.trim().isEmpty) return const [];
    try {
      final root = jsonDecode(body);
      if (root is! Map) return const [];
      final data = root['data'];
      if (data is! Map) return const [];
      final days = data['days'];
      if (days is! List) return const [];
      return days
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static int _int(Object? raw) => _intOrNull(raw) ?? 0;

  static int? _intOrNull(Object? raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toInt();
    return int.tryParse('$raw');
  }

  static double? _doubleOrNull(Object? raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    return double.tryParse('$raw');
  }

  static List<HealthWorkout> _workouts(Object? raw) {
    if (raw is! List) return const [];
    final out = <HealthWorkout>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final type = _strOrNull(item['type']);
      final minutes = _intOrNull(item['minutes']);
      if (type == null || minutes == null) continue;
      out.add(HealthWorkout(type: type, minutes: minutes));
    }
    return List.unmodifiable(out);
  }

  static String? _strOrNull(Object? raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.isEmpty || text == 'null') return null;
    return text;
  }
}
