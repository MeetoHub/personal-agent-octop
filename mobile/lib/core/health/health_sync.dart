import 'dart:async';

import 'package:flutter/foundation.dart';

import '../sync/sync_repository.dart';
import '../system/native_health.dart';

/// 一次同步的结果摘要，设置页直接读这些字段。
class HealthSyncState {
  const HealthSyncState({
    this.lastSyncAt,
    this.lastDayCount = 0,
    this.lastError = '',
    this.syncing = false,
  });

  /// 最近一次成功推送的时间；从未成功过时为空。
  final DateTime? lastSyncAt;

  /// 最近一次成功推送的天数。
  final int lastDayCount;

  /// 最近一次失败的原因；成功后清空。
  final String lastError;

  /// 正在执行 collect + push。
  final bool syncing;

  bool get everSynced => lastSyncAt != null;

  HealthSyncState copyWith({
    DateTime? lastSyncAt,
    int? lastDayCount,
    String? lastError,
    bool? syncing,
  }) =>
      HealthSyncState(
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        lastDayCount: lastDayCount ?? this.lastDayCount,
        lastError: lastError ?? this.lastError,
        syncing: syncing ?? this.syncing,
      );
}

/// 健康数据上云：读本机健康/用机数据 → 按天合并 → 推到云端
/// `POST /api/health-data/days`。
///
/// 只做「已登录用户的自己的数据」：没有 app_key（token 为空）时直接跳过。
/// 失败静默，不弹提示；最后错误留给设置页展示。
class HealthSync {
  HealthSync._();

  static final HealthSync instance = HealthSync._();

  /// 健康数据回看 90 天（Health Connect 侧 cap 365）。
  static const healthDays = 90;

  /// 进程内第一次同步做一次深度回填：Health Connect 里有多少天就尽量取多少。
  static const backfillDays = 365;
  bool _deepBackfilled = false;

  /// 用机数据回看 14 天（原生侧单次上限就是 14）。
  static const usageDays = 14;

  /// 云端接口单次最多 400 天。
  static const maxPushDays = 400;

  /// 成功推送后 10 分钟内不重复推（force 可绕过）。
  static const throttle = Duration(minutes: 10);

  /// 回到前台时，距上次成功超过 1 小时才补一次。
  static const resumeInterval = Duration(hours: 1);

  /// App 存活期间每 6 小时推一次。
  static const periodicInterval = Duration(hours: 6);

  final ValueNotifier<HealthSyncState> state = ValueNotifier<HealthSyncState>(
    const HealthSyncState(),
  );

  Future<bool>? _running;
  Timer? _timer;

  bool get _loggedIn => SyncRepository().client.token.trim().isNotEmpty;

  /// App 存活期间的 6 小时定时同步；重复调用无副作用。
  void start() {
    _timer ??= Timer.periodic(periodicInterval, (_) {
      unawaited(syncNow());
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// App 回到前台：距上次成功超过 1 小时才补一次。
  Future<void> onAppResumed() async {
    final last = state.value.lastSyncAt;
    if (last != null && DateTime.now().difference(last) < resumeInterval) {
      return;
    }
    await syncNow(force: true);
  }

  /// 采集并推送；成功返回 true。
  ///
  /// - 未登录直接返回 false；
  /// - 非 force 时，距上次成功不足 [throttle] 直接跳过；
  /// - 已有同步在跑时复用同一个 Future。
  Future<bool> syncNow({bool force = false}) {
    final running = _running;
    if (running != null) return running;
    final last = state.value.lastSyncAt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < throttle) {
      return Future<bool>.value(false);
    }
    final future = _run();
    _running = future;
    return future.whenComplete(() {
      _running = null;
    });
  }

  Future<bool> _run() async {
    if (!_loggedIn) return false;
    state.value = state.value.copyWith(syncing: true);
    try {
      final days = await collectDays();
      if (days.isEmpty) {
        _deepBackfilled = true;
        state.value = state.value.copyWith(
          syncing: false,
          lastSyncAt: DateTime.now(),
          lastDayCount: 0,
          lastError: '',
        );
        return true;
      }
      final ok = await SyncRepository().pushHealthDays(days);
      if (ok) _deepBackfilled = true;
      state.value = state.value.copyWith(
        syncing: false,
        lastSyncAt: ok ? DateTime.now() : null,
        lastDayCount: ok ? days.length : null,
        lastError: ok ? '' : '云端未确认，请稍后重试',
      );
      return ok;
    } catch (e) {
      state.value = state.value.copyWith(
        syncing: false,
        lastError: '同步失败：$e',
      );
      return false;
    }
  }

  /// 采集健康 90 天 + 用机 14 天，按 date 合并成云端契约里的行。
  ///
  /// 没有数据的日期不生成行：全空的 HealthDay 直接跳过，
  /// 用机数据则把字段并进已有行（或单独成行）。
  Future<List<Map<String, Object?>>> collectDays() async {
    final requestedDays = _deepBackfilled ? healthDays : backfillDays;
    final health = await NativeHealth.daily(
      days: requestedDays,
      includeToday: true,
    );
    final usage = await NativeHealth.usageDaily(
      days: usageDays,
      includeToday: true,
    );

    final merged = <String, Map<String, Object?>>{};

    for (final day in health) {
      final date = day.date.trim();
      if (date.isEmpty) continue;
      final row = <String, Object?>{'date': date};
      if (day.steps != null) {
        row['steps'] = day.steps;
        if (day.stepsSource != null) row['steps_source'] = day.stepsSource;
      }
      if (day.sleepMinutes != null) {
        row['sleep_minutes'] = day.sleepMinutes;
      }
      if (day.heartAvg != null) row['heart_avg'] = day.heartAvg;
      if (day.heartMin != null) row['heart_min'] = day.heartMin;
      if (day.heartMax != null) row['heart_max'] = day.heartMax;
      if (day.weightKg != null) row['weight_kg'] = day.weightKg;
      if (day.workouts.isNotEmpty) {
        row['workouts'] = [
          for (final w in day.workouts)
            <String, Object?>{'type': w.type, 'minutes': w.minutes},
        ];
      }
      // 只有 date 说明这一天 Health Connect 里什么都没有，不造数据。
      if (row.length > 1) merged[date] = row;
    }

    for (final day in usage) {
      final date = day.date.trim();
      if (date.isEmpty) continue;
      final row = merged.putIfAbsent(
        date,
        () => <String, Object?>{'date': date},
      );
      row['screen_minutes'] = day.screenMinutes;
      row['unlocks'] = day.unlocks;
      if (day.lateNightMinutes > 0) {
        row['late_night_minutes'] = day.lateNightMinutes;
      }
      final topApp = day.topApp.trim();
      if (topApp.isNotEmpty) {
        row['top_app'] = topApp;
        if (day.topAppMinutes > 0) row['top_app_minutes'] = day.topAppMinutes;
      }
    }

    final days = merged.values.toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    if (days.length > maxPushDays) {
      return days.sublist(days.length - maxPushDays);
    }
    return days;
  }
}
