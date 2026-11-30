import 'dart:async';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health/health_sync.dart';
import '../../core/system/native_health.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';

const int _stepGoal = 8000;
const int _usageMaxDays = 14;

const Map<String, String> _workoutLabels = {
  'walking': '走路',
  'running': '跑步',
  'running_treadmill': '跑步机',
  'biking': '骑行',
  'biking_stationary': '动感单车',
  'swimming_pool': '游泳',
  'swimming_open_water': '公开水域游泳',
  'hiking': '徒步',
  'yoga': '瑜伽',
  'strength_training': '力量训练',
};

const List<String> _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

class HealthScreen extends StatefulWidget {
  const HealthScreen({super.key});

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen> {
  HealthStatus? _status;
  List<HealthDay> _health = const [];
  List<UsageDay> _usage = const [];
  bool _loading = true;
  bool _error = false;
  bool _activityOk = true;
  int _rangeDays = 7;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final status = await NativeHealth.status();
      final health = await NativeHealth.daily(days: 31, includeToday: true);
      final usage = await NativeHealth.usageDaily(
        days: _usageMaxDays,
        includeToday: true,
      );
      final activity = await NativeHealth.activityGranted();
      if (!mounted) return;
      setState(() {
        _status = status;
        _health = health;
        _usage = usage;
        _activityOk = activity;
        _loading = false;
      });
      // 刷新成功顺手把最新数据推到云端（未登录时内部跳过）。
      unawaited(HealthSync.instance.syncNow(force: true));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final days = _merge();
    final today = days.isEmpty ? null : days.last;
    final range = _rangeOf(days);
    final status = _status;
    final granted = status?.granted ?? 0;
    final usageOk = status?.usageAccess ?? false;
    final needsAuth = status == null || granted < status.total || !usageOk;
    final showSkeleton = _loading && _health.isEmpty && _usage.isEmpty;
    final todayKey = _dateKey(DateTime.now());
    final subtitle = today == null
        ? '今天'
        : today.date == todayKey
        ? '今天 · ${_prettyDate(today.date)}'
        : '最新 · ${_prettyDate(today.date)}';

    final pastUsage = _usage.length <= 1
        ? <UsageDay>[]
        : _usage.sublist(0, _usage.length - 1);
    final usageWindow = pastUsage.length <= _usageMaxDays
        ? pastUsage
        : pastUsage.sublist(pastUsage.length - _usageMaxDays);

    final hasHeart = range.any(_hasHeartData);
    final hasWorkout = range.any((d) => d.workouts.isNotEmpty);
    final hasWeight = range.any((d) => d.weightKg != null);

    return RefreshIndicator(
      onRefresh: _load,
      color: c.brand,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.paddingOf(context).top + 14,
          20,
          28,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '健康',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 13, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              PillButton(text: '刷新', filled: false, onTap: _load),
            ],
          ),
          if (showSkeleton) ...[
            const SizedBox(height: 14),
            const _LoadingSkeleton(),
          ] else ...[
            if (_error) ...[
              const SizedBox(height: 14),
              _ErrorNotice(hasData: days.isNotEmpty),
            ],
            if (needsAuth) ...[
              const SizedBox(height: 14),
              _AuthBanner(
                status: status,
                onOpen: () => context.push('/settings/health'),
              ),
            ],
            if (today?.steps == null && !_activityOk) ...[
              const SizedBox(height: 14),
              _StepAuthCard(
                onGrant: () async {
                  await NativeHealth.requestActivity();
                  await _load();
                },
              ),
            ],
            const SizedBox(height: 14),
            _HeroCard(
              day: today,
              granted: granted,
              usageOk: usageOk,
              onTap: today == null
                  ? null
                  : () => _showDayDetail(context, today, usageOk),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  '趋势',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const Spacer(),
                _RangeToggle(
                  value: _rangeDays,
                  onChanged: (value) => setState(() => _rangeDays = value),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _StepsCard(
              days: range,
              rangeDays: _rangeDays,
              onSelect: (day) => _showDayDetail(context, day, usageOk),
            ),
            const SizedBox(height: 14),
            _SleepScreenCard(
              days: range,
              rangeDays: _rangeDays,
              onSelect: (day) => _showDayDetail(context, day, usageOk),
            ),
            if (hasHeart) ...[
              const SizedBox(height: 14),
              _HeartCard(days: range, rangeDays: _rangeDays),
            ],
            if (hasWorkout) ...[
              const SizedBox(height: 14),
              _WorkoutCard(days: range, rangeDays: _rangeDays),
            ],
            if (hasWeight) ...[
              const SizedBox(height: 14),
              _WeightCard(days: range, rangeDays: _rangeDays),
            ],
            const SizedBox(height: 14),
            _UsageCard(
              days: usageWindow,
              nights: range,
              usageOk: usageOk,
              rangeDays: _rangeDays,
            ),
            const SizedBox(height: 14),
            Text(
              '步数和用机情况本机就能读；睡眠、心率、运动、体重需要 Health Connect 授权，并由手表/手环或健康 App 写入。用机数据最多读取 14 天。',
              style: TextStyle(
                fontSize: 10,
                height: 15 / 10,
                color: c.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<_MergedDay> _merge() {
    final usage = {for (final u in _usage) u.date: u};
    final out = _health.map((h) {
      final u = usage[h.date];
      return _MergedDay(
        date: h.date,
        steps: h.steps,
        stepsSource: h.stepsSource,
        sleepMinutes: h.sleepMinutes,
        heartAvg: h.heartAvg,
        heartMin: h.heartMin,
        heartMax: h.heartMax,
        weightKg: h.weightKg,
        workouts: h.workouts,
        screenMinutes: u?.screenMinutes,
        unlocks: u?.unlocks,
        lateNightMinutes: u?.lateNightMinutes,
        topApp: u?.topApp ?? '',
        topAppMinutes: u?.topAppMinutes ?? 0,
      );
    }).toList()..sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  List<_MergedDay> _rangeOf(List<_MergedDay> days) {
    if (days.length <= _rangeDays) return days;
    return days.sublist(days.length - _rangeDays);
  }

  Future<void> _showDayDetail(
    BuildContext context,
    _MergedDay day,
    bool usageOk,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (_) => _DayDetailSheet(day: day, usageOk: usageOk),
    );
  }
}

class _MergedDay {
  const _MergedDay({
    required this.date,
    this.steps,
    this.stepsSource,
    this.sleepMinutes,
    this.heartAvg,
    this.heartMin,
    this.heartMax,
    this.weightKg,
    this.workouts = const [],
    this.screenMinutes,
    this.unlocks,
    this.lateNightMinutes,
    this.topApp = '',
    this.topAppMinutes = 0,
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
  final int? screenMinutes;
  final int? unlocks;
  final int? lateNightMinutes;
  final String topApp;
  final int topAppMinutes;
}

bool _hasHeartData(_MergedDay day) =>
    day.heartAvg != null || day.heartMin != null || day.heartMax != null;

class _AuthBanner extends StatelessWidget {
  const _AuthBanner({required this.status, required this.onOpen});

  final HealthStatus? status;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final text = status == null
        ? '健康数据未读取'
        : status!.availability != 'available'
        ? '这台手机没有可用的 Health Connect；步数和用机情况仍可用'
        : !status!.usageAccess
        ? '用机情况未授权；步数已可用'
        : status!.granted == 0
        ? '步数、用机已可用；授权后可读睡眠、心率、运动、体重'
        : '已授权 ${status!.granted}/${status!.total}；步数和用机始终可用';
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusDot(color: c.warningText, size: 8),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '健康数据（可选）',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 11,
                        height: 16 / 11,
                        color: c.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          PillButton(text: '去授权', filled: true, onTap: onOpen),
        ],
      ),
    );
  }
}

class _StepAuthCard extends StatelessWidget {
  const _StepAuthCard({required this.onGrant});

  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '手机计步还没授权',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '没有手表时用手机自带计步器；授权「身体活动」后就能读今天的步数。',
                  style: TextStyle(
                    fontSize: 11,
                    height: 16 / 11,
                    color: c.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          PillButton(text: '去授权', filled: true, onTap: onGrant),
        ],
      ),
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.hasData});

  final bool hasData;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Row(
        children: [
          StatusDot(color: c.danger, size: 8),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hasData ? '刷新失败，正在显示上次读取的数据，下拉可重试' : '读取失败，请检查权限后下拉重试',
              style: TextStyle(
                fontSize: 11,
                height: 16 / 11,
                color: c.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RangeToggle extends StatelessWidget {
  const _RangeToggle({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(radiusFull),
        border: Border.all(color: c.borderSecondary),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final days in const [7, 30])
            Pressable(
              onTap: () => onChanged(days),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: durationFast),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: value == days ? c.brandLight : Colors.transparent,
                  borderRadius: BorderRadius.circular(radiusFull),
                ),
                child: Text(
                  '$days 天',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: value == days
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: value == days ? c.textPrimary : c.textTertiary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.day,
    required this.granted,
    required this.usageOk,
    this.onTap,
  });

  final _MergedDay? day;
  final int granted;
  final bool usageOk;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final steps = day?.steps;
    final progress = steps == null
        ? 0.0
        : (steps / _stepGoal).clamp(0.0, 1.0).toDouble();
    final sourceTag = switch (day?.stepsSource) {
      'sensor_estimate' => ('手机估算', c.warningText),
      'vivo_system' => ('本机计步', c.textTertiary),
      _ when granted == 0 && steps == null => ('未授权', c.textTertiary),
      _ => null,
    };
    final workoutMinutes = day?.workouts.fold<int>(
      0,
      (sum, w) => sum + w.minutes,
    );
    final sleepMinutes = day?.sleepMinutes;
    final screenMinutes = day?.screenMinutes;

    final card = Glass(
      borderRadius: BorderRadius.circular(22),
      tint: c.brand,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '今日概览',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: c.textSecondary,
                  ),
                ),
                const Spacer(),
                if (sourceTag != null)
                  Tag(text: sourceTag.$1, color: sourceTag.$2),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                steps == null ? '—' : _fmtInt(steps),
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 42,
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -1.2,
                                  color: steps == null
                                      ? c.textTertiary
                                      : c.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '步',
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        steps == null
                            ? '暂无步数 · 授权计步或下拉刷新'
                            : steps >= _stepGoal
                            ? '已达成目标 · 超出 ${_fmtInt(steps - _stepGoal)} 步'
                            : '还差 ${_fmtInt(_stepGoal - steps)} 步达成目标',
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 11,
                          height: 15 / 11,
                          color: c.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _GoalRing(progress: progress, hasSteps: steps != null),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _MiniMetric(
                    label: '睡眠',
                    value: sleepMinutes == null
                        ? '—'
                        : _fmtDurationShort(sleepMinutes),
                    sub: sleepMinutes == null
                        ? (granted == 0 ? '需授权' : '暂无')
                        : '昨晚',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniMetric(
                    label: '亮屏',
                    value: screenMinutes == null
                        ? '—'
                        : _fmtDurationShort(screenMinutes),
                    sub: screenMinutes == null
                        ? (usageOk ? '暂无' : '未授权')
                        : '今日',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MiniMetric(
                    label: '运动',
                    value: workoutMinutes == null
                        ? '—'
                        : _fmtDurationShort(workoutMinutes),
                    sub: '今日',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return card;
    return Pressable(scaleDown: 0.99, onTap: onTap, child: card);
  }
}

class _GoalRing extends StatelessWidget {
  const _GoalRing({required this.progress, required this.hasSteps});

  final double progress;
  final bool hasSteps;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SizedBox(
      width: 92,
      height: 92,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: progress),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => CustomPaint(
          painter: _GoalRingPainter(
            progress: value,
            color: c.brand,
            track: c.brand.withValues(alpha: 0.16),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasSteps ? '${(value * 100).round()}%' : '—',
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '目标 8000',
                  style: TextStyle(
                    fontSize: 8,
                    height: 1.1,
                    color: c.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoalRingPainter extends CustomPainter {
  _GoalRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = math.max(6.0, size.width * 0.085);
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, base);
    if (progress <= 0) return;
    final sweep = math.pi * 2 * progress.clamp(0.0, 1.0).toDouble();
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, fg);
  }

  @override
  bool shouldRepaint(covariant _GoalRingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value, this.sub = ''});

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final muted = value == '—' || value == '未授权' || value == '需授权';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: 10, color: c.textTertiary),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: muted ? c.textTertiary : c.textPrimary,
              ),
            ),
          ),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 1),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepsCard extends StatelessWidget {
  const _StepsCard({
    required this.days,
    required this.rangeDays,
    this.onSelect,
  });

  final List<_MergedDay> days;
  final int rangeDays;
  final ValueChanged<_MergedDay>? onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final values = days.map((d) => d.steps).whereType<int>().toList();
    final avg = values.isEmpty
        ? 0
        : values.reduce((a, b) => a + b) ~/ values.length;
    final max = values.isEmpty ? 0 : values.reduce((a, b) => math.max(a, b));
    final latest = days.isEmpty ? null : days.last;
    final latestLabel = latest == null
        ? ''
        : latest.date == _dateKey(DateTime.now())
        ? '今天'
        : '最新';
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '步数',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '近 $rangeDays 天',
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            values.isEmpty
                ? '授权并同步后显示每日步数'
                : '日均 ${_fmtInt(avg)} 步 · 最高 ${_fmtInt(max)} 步'
                      '${latest?.steps == null ? '' : ' · $latestLabel ${_fmtInt(latest!.steps!)} 步'}',
            style: TextStyle(fontSize: 10, color: c.textTertiary),
          ),
          const SizedBox(height: 14),
          if (days.isEmpty)
            const EmptyHint(text: '还没有步数数据')
          else
            _StepBars(days: days, onSelect: onSelect),
        ],
      ),
    );
  }
}

class _StepBars extends StatelessWidget {
  const _StepBars({required this.days, this.onSelect});

  final List<_MergedDay> days;
  final ValueChanged<_MergedDay>? onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final dense = days.length > 7;
    final max = days
        .map((d) => d.steps)
        .whereType<int>()
        .fold<int>(1, (a, b) => math.max(a, b));
    return Column(
      children: [
        SizedBox(
          height: 100,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < days.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSelect == null ? null : () => onSelect!(days[i]),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        SizedBox(
                          height: 12,
                          child: i == days.length - 1 || !dense
                              ? Text(
                                  _compactSteps(days[i].steps),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 8,
                                    height: 1.2,
                                    color: c.textSecondary,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(height: 3),
                        Container(
                          height: days[i].steps == null
                              ? 2
                              : (78 * days[i].steps! / max)
                                    .clamp(4, 78)
                                    .toDouble(),
                          margin: EdgeInsets.symmetric(
                            horizontal: dense ? 1.5 : 5,
                          ),
                          decoration: BoxDecoration(
                            color: days[i].steps == null
                                ? c.borderInput
                                : i == days.length - 1
                                ? c.brand
                                : c.brand.withValues(alpha: 0.36),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        _AxisLabels(days: days),
      ],
    );
  }
}

class _SleepScreenCard extends StatelessWidget {
  const _SleepScreenCard({
    required this.days,
    required this.rangeDays,
    this.onSelect,
  });

  final List<_MergedDay> days;
  final int rangeDays;
  final ValueChanged<_MergedDay>? onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final sleep = days.map((d) => d.sleepMinutes).whereType<int>().toList();
    final screen = days.map((d) => d.screenMinutes).whereType<int>().toList();
    final hasAny = sleep.isNotEmpty || screen.isNotEmpty;
    final sleepAvg = sleep.isEmpty
        ? null
        : sleep.reduce((a, b) => a + b) ~/ sleep.length;
    final screenAvg = screen.isEmpty
        ? null
        : screen.reduce((a, b) => a + b) ~/ screen.length;
    final avgText =
        '平均睡眠 ${sleepAvg == null ? '—' : _fmtDuration(sleepAvg)}'
        ' · 平均亮屏 ${screenAvg == null ? '—' : _fmtDuration(screenAvg)}'
        '${rangeDays > _usageMaxDays ? ' · 亮屏最多 14 天' : ''}';
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '睡眠 & 亮屏',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '近 $rangeDays 天',
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              _LegendDot(color: c.brand),
              const SizedBox(width: 5),
              Text(
                '睡眠',
                style: TextStyle(fontSize: 10, color: c.textSecondary),
              ),
              const SizedBox(width: 14),
              _LegendDot(color: c.info),
              const SizedBox(width: 5),
              Text(
                '亮屏',
                style: TextStyle(fontSize: 10, color: c.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(avgText, style: TextStyle(fontSize: 10, color: c.textTertiary)),
          const SizedBox(height: 14),
          if (!hasAny)
            const EmptyHint(text: '授权后显示睡眠与亮屏对比')
          else
            _SleepScreenBars(days: days, onSelect: onSelect),
        ],
      ),
    );
  }
}

class _SleepScreenBars extends StatelessWidget {
  const _SleepScreenBars({required this.days, this.onSelect});

  final List<_MergedDay> days;
  final ValueChanged<_MergedDay>? onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final dense = days.length > 7;
    final max = days
        .expand((d) => [d.sleepMinutes, d.screenMinutes])
        .whereType<int>()
        .fold<int>(1, (a, b) => math.max(a, b));

    Widget bar(int? value, Color color) {
      return Container(
        width: dense ? 3 : 8,
        height: value == null ? 2 : (78 * value / max).clamp(4, 78).toDouble(),
        decoration: BoxDecoration(
          color: value == null ? c.borderInput : color.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(3),
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 100,
          child: Row(
            children: [
              for (final day in days)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSelect == null ? null : () => onSelect!(day),
                    child: SizedBox(
                      height: 100,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          bar(day.sleepMinutes, c.brand),
                          SizedBox(width: dense ? 1 : 3),
                          bar(day.screenMinutes, c.info),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        _AxisLabels(days: days),
      ],
    );
  }
}

class _AxisLabels extends StatelessWidget {
  const _AxisLabels({required this.days});

  final List<_MergedDay> days;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final style = TextStyle(fontSize: 8, height: 1.2, color: c.textTertiary);
    if (days.isEmpty) return const SizedBox.shrink();
    if (days.length <= 7) {
      return Row(
        children: [
          for (final day in days)
            Expanded(
              child: Text(
                _shortDate(day.date),
                textAlign: TextAlign.center,
                maxLines: 1,
                style: style,
              ),
            ),
        ],
      );
    }
    return Row(
      children: [
        Text(_shortDate(days.first.date), style: style),
        const Spacer(),
        Text(_shortDate(days.last.date), style: style),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _HeartCard extends StatelessWidget {
  const _HeartCard({required this.days, required this.rangeDays});

  final List<_MergedDay> days;
  final int rangeDays;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final avgs = days.map((d) => d.heartAvg).whereType<int>().toList();
    final mins = days.map((d) => d.heartMin).whereType<int>().toList();
    final maxs = days.map((d) => d.heartMax).whereType<int>().toList();
    final avg = avgs.isEmpty
        ? null
        : (avgs.reduce((a, b) => a + b) / avgs.length).round();
    final min = mins.isEmpty ? null : mins.reduce((a, b) => math.min(a, b));
    final max = maxs.isEmpty ? null : maxs.reduce((a, b) => math.max(a, b));
    final series = days.map((d) => d.heartAvg).toList();
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '心率',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '近 $rangeDays 天',
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MiniMetric(
                  label: '均值',
                  value: avg == null ? '—' : '$avg',
                  sub: '次/分',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniMetric(
                  label: '最低',
                  value: min == null ? '—' : '$min',
                  sub: '次/分',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniMetric(
                  label: '最高',
                  value: max == null ? '—' : '$max',
                  sub: '次/分',
                ),
              ),
            ],
          ),
          if (avgs.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 76,
              width: double.infinity,
              child: CustomPaint(
                painter: _HeartLinePainter(
                  values: series,
                  color: c.brand,
                  grid: c.borderSecondary,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '曲线为每日均值',
              style: TextStyle(fontSize: 9, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeartLinePainter extends CustomPainter {
  _HeartLinePainter({
    required this.values,
    required this.color,
    required this.grid,
  });

  final List<int?> values;
  final Color color;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final valid = values.whereType<int>().toList();
    if (valid.isEmpty) return;
    var lo = valid.reduce((a, b) => math.min(a, b)).toDouble();
    var hi = valid.reduce((a, b) => math.max(a, b)).toDouble();
    if (hi == lo) {
      hi += 1;
      lo -= 1;
    }
    const pad = 5.0;
    double xAt(int index) => values.length == 1
        ? size.width / 2
        : size.width * index / (values.length - 1);
    double yAt(int value) =>
        pad + (hi - value) / (hi - lo) * (size.height - pad * 2);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    final dot = Paint()..color = color;
    final halo = Paint()..color = color.withValues(alpha: 0.18);
    var segment = <Offset>[];

    void flush() {
      if (segment.isEmpty) return;
      if (segment.length > 1) {
        final path = Path()..moveTo(segment.first.dx, segment.first.dy);
        for (var i = 1; i < segment.length; i++) {
          path.lineTo(segment[i].dx, segment[i].dy);
        }
        canvas.drawPath(path, line);
      }
      for (final point in segment) {
        canvas.drawCircle(point, 4.5, halo);
        canvas.drawCircle(point, 2.2, dot);
      }
      segment = <Offset>[];
    }

    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) {
        flush();
        continue;
      }
      segment.add(Offset(xAt(i), yAt(value)));
    }
    flush();
  }

  @override
  bool shouldRepaint(covariant _HeartLinePainter old) =>
      old.values != values || old.color != color || old.grid != grid;
}

class _WorkoutCard extends StatelessWidget {
  const _WorkoutCard({required this.days, required this.rangeDays});

  final List<_MergedDay> days;
  final int rangeDays;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    var total = 0;
    for (final day in days) {
      for (final workout in day.workouts) {
        total += workout.minutes;
      }
    }
    final rows = <(String, List<HealthWorkout>)>[];
    for (final day in days.reversed) {
      if (day.workouts.isEmpty) continue;
      rows.add((day.date, day.workouts));
      if (rows.length >= 4) break;
    }
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '运动',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '近 $rangeDays 天 · $total 分钟',
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final row in rows) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 46,
                  child: Text(
                    _shortDate(row.$1),
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  ),
                ),
                Expanded(
                  child: Text(
                    row.$2
                        .map(
                          (w) =>
                              '${_workoutLabels[w.type] ?? w.type} ${w.minutes} 分钟',
                        )
                        .join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      color: c.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _WeightCard extends StatelessWidget {
  const _WeightCard({required this.days, required this.rangeDays});

  final List<_MergedDay> days;
  final int rangeDays;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final points = [
      for (final day in days)
        if (day.weightKg != null) (day.date, day.weightKg!),
    ];
    if (points.isEmpty) return const SizedBox.shrink();
    final latest = points.last;
    final first = points.first;
    final delta = latest.$2 - first.$2;
    final deltaText = delta == 0
        ? '与最早记录持平'
        : '较 ${_shortDate(first.$1)} ${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)} kg';
    return OctopCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '体重',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '近 $rangeDays 天',
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  deltaText,
                  style: TextStyle(fontSize: 11, color: c.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${latest.$2.toStringAsFixed(1)} kg',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({
    required this.days,
    required this.nights,
    required this.usageOk,
    required this.rangeDays,
  });

  final List<UsageDay> days;
  final List<_MergedDay> nights;
  final bool usageOk;
  final int rangeDays;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final lateTotal = nights
        .map((e) => e.lateNightMinutes)
        .whereType<int>()
        .fold<int>(0, (a, b) => a + b);
    final top = _topApp();
    final canShow = usageOk && days.isNotEmpty;
    final windowLabel = rangeDays > 7 ? '14 天' : '7 天';
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '用机情况 · $windowLabel',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Tag(
                text: usageOk ? '已授权' : '未授权',
                color: usageOk ? c.success : c.textTertiary,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!canShow) ...[
            Text(
              usageOk ? '还没有用机记录，明天再来看看。' : '打开「使用情况访问」后，这里会显示亮屏、解锁和深夜使用。',
              style: TextStyle(
                fontSize: 11,
                height: 16 / 11,
                color: c.textTertiary,
              ),
            ),
            if (!usageOk) ...[
              const SizedBox(height: 10),
              PillButton(
                text: '去开启',
                filled: false,
                onTap: () => unawaited(NativeHealth.openUsageSettings()),
              ),
            ],
          ] else ...[
            _UsageRow(
              '日均亮屏',
              _fmtDuration(
                days.map((e) => e.screenMinutes).reduce((a, b) => a + b) ~/
                    days.length,
              ),
            ),
            _UsageRow(
              '日均解锁',
              '${days.map((e) => e.unlocks).reduce((a, b) => a + b) ~/ days.length} 次',
            ),
            _UsageRow('深夜使用', _fmtDuration(lateTotal)),
            if (top != null)
              _UsageRow(
                '最常用',
                '${top.$1} · ${(top.$2 / days.length).round()} 分钟/天',
              ),
            const SizedBox(height: 4),
            Text(
              '每晚 23:00 – 06:00，含昨晚'
              '${rangeDays > _usageMaxDays ? ' · 用机数据最多读取 14 天' : ''}',
              style: TextStyle(fontSize: 9, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }

  (String, int)? _topApp() {
    final totals = <String, int>{};
    for (final day in days) {
      if (day.topApp.trim().isEmpty) continue;
      totals[day.topApp] = (totals[day.topApp] ?? 0) + day.topAppMinutes;
    }
    if (totals.isEmpty) return null;
    final entry = totals.entries.reduce((a, b) => b.value > a.value ? b : a);
    if (entry.key.trim().isEmpty) return null;
    return (entry.key, entry.value);
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: c.textSecondary)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayDetailSheet extends StatelessWidget {
  const _DayDetailSheet({required this.day, required this.usageOk});

  final _MergedDay day;
  final bool usageOk;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final source = switch (day.stepsSource) {
      'sensor_estimate' => ('手机估算', c.warningText),
      'vivo_system' => ('本机计步', c.textTertiary),
      _ => null,
    };
    final workouts = day.workouts
        .map((w) => '${_workoutLabels[w.type] ?? w.type} ${w.minutes} 分钟')
        .join(' · ');
    final usageEmpty = usageOk ? '暂无' : '未授权';
    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.74,
          ),
          child: Glass(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _prettyDate(day.date),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${_weekdayOf(day.date)} · 当天明细',
                              style: TextStyle(
                                fontSize: 11,
                                color: c.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (source != null)
                        Tag(text: source.$1, color: source.$2),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _DetailRow(
                    '步数',
                    day.steps == null ? '暂无' : '${_fmtInt(day.steps!)} 步',
                  ),
                  _DetailRow(
                    '睡眠',
                    day.sleepMinutes == null
                        ? '暂无'
                        : _fmtDuration(day.sleepMinutes),
                  ),
                  if (_hasHeartData(day)) _DetailRow('心率', _heartText(day)),
                  _DetailRow(
                    '亮屏',
                    day.screenMinutes == null
                        ? usageEmpty
                        : _fmtDuration(day.screenMinutes),
                  ),
                  _DetailRow(
                    '解锁',
                    day.unlocks == null ? usageEmpty : '${day.unlocks} 次',
                  ),
                  _DetailRow(
                    '深夜使用',
                    day.lateNightMinutes == null
                        ? usageEmpty
                        : _fmtDuration(day.lateNightMinutes),
                  ),
                  if (day.topApp.trim().isNotEmpty)
                    _DetailRow(
                      '最常用',
                      '${day.topApp} · ${day.topAppMinutes} 分钟',
                    ),
                  _DetailRow('运动', workouts.isEmpty ? '暂无' : workouts),
                  if (day.weightKg != null)
                    _DetailRow('体重', '${day.weightKg!.toStringAsFixed(1)} kg'),
                  const SizedBox(height: 6),
                  Text(
                    '深夜 = 前晚 23:00 – 今早 6:00',
                    style: TextStyle(fontSize: 9, color: c.textTertiary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                height: 19 / 13,
                fontWeight: FontWeight.w500,
                color: c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingSkeleton extends StatefulWidget {
  const _LoadingSkeleton();

  @override
  State<_LoadingSkeleton> createState() => _LoadingSkeletonState();
}

class _LoadingSkeletonState extends State<_LoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.45,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;

    Widget bar({double width = 100, double height = 12, double radius = 6}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: c.bgTertiary,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
    }

    Widget skeletonCard({required double height, required Widget child}) {
      return Glass(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      );
    }

    return FadeTransition(
      opacity: _opacity,
      child: Column(
        children: [
          skeletonCard(
            height: 156,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bar(width: 88),
                          const SizedBox(height: 12),
                          bar(width: 150, height: 34, radius: 10),
                          const SizedBox(height: 8),
                          bar(width: 120, height: 10),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: c.bgTertiary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: bar(height: 42, radius: 14)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          skeletonCard(
            height: 190,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(width: 74),
                const SizedBox(height: 8),
                bar(width: 170, height: 10),
                const SizedBox(height: 18),
                SizedBox(
                  height: 92,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final h in const [
                        32.0,
                        50.0,
                        42.0,
                        68.0,
                        56.0,
                        82.0,
                        62.0,
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Container(
                              height: h,
                              decoration: BoxDecoration(
                                color: c.bgTertiary,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          skeletonCard(
            height: 124,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(width: 100),
                const SizedBox(height: 14),
                bar(width: double.infinity, height: 10),
                const SizedBox(height: 10),
                bar(width: double.infinity, height: 10),
                const SizedBox(height: 10),
                bar(width: 180, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _fmtInt(int value) {
  final text = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
    buffer.write(text[i]);
  }
  return buffer.toString();
}

String _fmtDuration(int? minutes, {String empty = '—'}) {
  if (minutes == null) return empty;
  final hours = minutes ~/ 60;
  final mins = minutes % 60;
  if (hours <= 0) return '$mins 分钟';
  return '$hours 小时 $mins 分';
}

String _fmtDurationShort(int? minutes) {
  if (minutes == null) return '—';
  final hours = minutes ~/ 60;
  final mins = minutes % 60;
  if (hours <= 0) return '$mins 分';
  return '$hours时${mins.toString().padLeft(2, '0')}分';
}

String _compactSteps(int? value) {
  if (value == null) return '—';
  if (value >= 10000) {
    final tenths = value * 10 ~/ 10000;
    return tenths % 10 == 0
        ? '${tenths ~/ 10}W'
        : '${tenths ~/ 10}.${tenths % 10}W';
  }
  if (value >= 1000) {
    final tenths = value * 10 ~/ 1000;
    return tenths % 10 == 0
        ? '${tenths ~/ 10}K'
        : '${tenths ~/ 10}.${tenths % 10}K';
  }
  return '$value';
}

String _heartText(_MergedDay day) {
  final parts = <String>[];
  if (day.heartAvg != null) parts.add('均值 ${day.heartAvg}');
  if (day.heartMin != null) parts.add('最低 ${day.heartMin}');
  if (day.heartMax != null) parts.add('最高 ${day.heartMax}');
  if (parts.isEmpty) return '暂无';
  return '${parts.join(' · ')} 次/分';
}

String _prettyDate(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) return iso;
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (month == null || day == null) return iso;
  return '$month 月 $day 日';
}

String _shortDate(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) return iso;
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (month == null || day == null) return iso;
  return '$month/$day';
}

String _weekdayOf(String iso) {
  final date = DateTime.tryParse(iso);
  if (date == null) return '';
  return _weekdays[date.weekday - 1];
}

String _dateKey(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-'
    '${dt.month.toString().padLeft(2, '0')}-'
    '${dt.day.toString().padLeft(2, '0')}';
