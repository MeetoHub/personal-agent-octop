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

class HealthDay {
  const HealthDay({
    required this.date,
    this.steps,
    this.stepsSource,
    this.sleepMinutes,
    this.heartAvg,
  });

  final String date;
  final int? steps;
  final String? stepsSource;
  final int? sleepMinutes;
  final int? heartAvg;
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
          (o) => HealthDay(
            date: '${o['date'] ?? ''}',
            steps: _intOrNull(o['steps']),
            stepsSource: _strOrNull(o['steps_source']),
            sleepMinutes: _intOrNull(o['sleep_minutes']),
            heartAvg: o['heart_rate'] is Map
                ? _intOrNull((o['heart_rate'] as Map)['avg'])
                : null,
          ),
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

  static Future<void> requestPermissions() =>
      _channel.invokeMethod<void>('health.requestPermissions');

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

  static String? _strOrNull(Object? raw) {
    final text = '${raw ?? ''}'.trim();
    if (text.isEmpty || text == 'null') return null;
    return text;
  }
}
