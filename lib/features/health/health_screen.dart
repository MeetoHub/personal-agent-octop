import 'package:material_ui/material_ui.dart';

import '../../core/system/native_health.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/common.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final status = await NativeHealth.status();
      final health = await NativeHealth.daily(days: 8, includeToday: true);
      final usage = await NativeHealth.usageDaily(days: 8, includeToday: true);
      if (!mounted) return;
      setState(() {
        _status = status;
        _health = health;
        _usage = usage;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final days = _merge();
    final today = days.isEmpty ? null : days.last;
    final chartDays = days.length <= 7
        ? days
        : days.sublist(days.length - 7);
    final status = _status;
    final needsAuth = status == null ||
        status.granted < status.total ||
        !status.usageAccess;

    return RefreshIndicator(
      onRefresh: _load,
      color: c.brand,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.paddingOf(context).top + 14,
          20,
          120,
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
                      today == null ? '今天' : '今天 · ${_prettyDate(today.date)}',
                      style: TextStyle(fontSize: 13, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              PillButton(text: '刷新', filled: false, onTap: _load),
            ],
          ),
          if (_loading) ...[
            const SizedBox(height: 20),
            const EmptyHint(text: '正在读取…'),
          ] else ...[
            if (needsAuth) ...[
              const SizedBox(height: 14),
              _AuthBanner(
                status: status,
                onHealth: NativeHealth.requestPermissions,
                onUsage: NativeHealth.openUsageSettings,
              ),
            ],
            const SizedBox(height: 14),
            _TodayCard(day: today),
            const SizedBox(height: 14),
            _StepsCard(days: chartDays),
            const SizedBox(height: 14),
            _UsageCard(
              days: chartDays,
              usageAccess: status?.usageAccess ?? false,
            ),
            const SizedBox(height: 14),
            Text(
              '步数和用机情况本机就能读；睡眠、心率、运动、体重需要 Health Connect 授权，并由手表/手环或健康 App 写入。',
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
        screenMinutes: u?.screenMinutes,
        unlocks: u?.unlocks,
        lateNightMinutes: u?.lateNightMinutes,
        topApp: u?.topApp ?? '',
        topAppMinutes: u?.topAppMinutes ?? 0,
      );
    }).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  String _prettyDate(String iso) {
    final parts = iso.split('-');
    if (parts.length != 3) return iso;
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (month == null || day == null) return iso;
    return '$month 月 $day 日';
  }
}

class _MergedDay {
  const _MergedDay({
    required this.date,
    this.steps,
    this.stepsSource,
    this.sleepMinutes,
    this.heartAvg,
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
  final int? screenMinutes;
  final int? unlocks;
  final int? lateNightMinutes;
  final String topApp;
  final int topAppMinutes;
}

class _AuthBanner extends StatelessWidget {
  const _AuthBanner({
    required this.status,
    required this.onHealth,
    required this.onUsage,
  });

  final HealthStatus? status;
  final VoidCallback onHealth;
  final VoidCallback onUsage;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final text = status == null
        ? '健康数据未读取'
        : !status!.available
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
              Text(
                '健康数据（可选）',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              height: 16 / 11,
              color: c.textTertiary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              if (status?.available == true)
                PillButton(text: '授权健康', filled: true, onTap: onHealth),
              if (status?.usageAccess != true)
                PillButton(text: '开用机权限', filled: false, onTap: onUsage),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.day});

  final _MergedDay? day;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '今天',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _StatTile('步数', _steps(day?.steps), '步')),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile('亮屏', _duration(day?.screenMinutes), ''),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  '解锁',
                  day?.unlocks == null ? '—' : '${day!.unlocks}',
                  '次',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatTile('睡眠', _duration(day?.sleepMinutes), ''),
              ),
            ],
          ),
          if (day?.heartAvg != null) ...[
            const SizedBox(height: 10),
            Text(
              '心率均值 ${day!.heartAvg} 次/分',
              style: TextStyle(fontSize: 11, color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  String _steps(int? v) => v == null ? '—' : _format(v);

  static String _format(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  static String _duration(int? minutes) {
    if (minutes == null) return '—';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return h > 0 ? '$h 小时 $m 分' : '$m 分钟';
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.label, this.value, this.unit);

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: c.textTertiary),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: value == '—' ? c.textTertiary : c.textPrimary,
            ),
          ),
          if (unit.isNotEmpty)
            Text(
              unit,
              style: TextStyle(fontSize: 9, color: c.textTertiary),
            ),
        ],
      ),
    );
  }
}

class _StepsCard extends StatelessWidget {
  const _StepsCard({required this.days});

  final List<_MergedDay> days;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final values = days.map((e) => e.steps).whereType<int>().toList();
    final avg = values.isEmpty ? 0 : values.reduce((a, b) => a + b) ~/ values.length;
    final max = values.isEmpty ? 0 : values.reduce((a, b) => a > b ? a : b);
    final latest = days.isEmpty ? null : days.last.steps;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '最近 7 天 · 步数',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              if (latest != null)
                Text(
                  '今天 ${_TodayCard._format(latest)}',
                  style: TextStyle(fontSize: 11, color: c.textTertiary),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            values.isEmpty
                ? '授权并同步后，这里会出现每天的步数'
                : '日均 ${_TodayCard._format(avg)} 步 · 最高 ${_TodayCard._format(max)} 步',
            style: TextStyle(fontSize: 10, color: c.textTertiary),
          ),
          const SizedBox(height: 14),
          if (days.isEmpty)
            const EmptyHint(text: '还没有数据')
          else
            _Bars(
              values: days.map((e) => e.steps).toList(),
              labels: days.map((e) => _short(e.date)).toList(),
              color: c.brand,
            ),
        ],
      ),
    );
  }

  String _short(String iso) =>
      iso.length >= 10 ? iso.substring(5).replaceAll('-', '/') : iso;
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({required this.days, required this.usageAccess});

  final List<_MergedDay> days;
  final bool usageAccess;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final past = days.length <= 1 ? <_MergedDay>[] : days.sublist(0, days.length - 1);
    final top = past.where((e) => e.topAppMinutes > 0).toList()
      ..sort((a, b) => b.topAppMinutes.compareTo(a.topAppMinutes));
    final last = top.isEmpty ? null : top.first;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '用机情况',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              if (!usageAccess)
                Tag(text: '未授权', color: c.textTertiary),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            usageAccess
                ? '每晚 23:00 – 06:00，含昨晚'
                : '在系统设置里打开「使用情况访问」后可见',
            style: TextStyle(fontSize: 10, color: c.textTertiary),
          ),
          const SizedBox(height: 14),
          if (past.isEmpty)
            EmptyHint(text: usageAccess ? '还没有数据' : '未授权')
          else
            _Bars(
              values: past.map((e) => e.screenMinutes).toList(),
              labels: past.map((e) => _short(e.date)).toList(),
              color: c.success,
            ),
          if (last != null) ...[
            const SizedBox(height: 10),
            Text(
              '最常用：${last.topApp} · ${_TodayCard._duration(last.topAppMinutes)}',
              style: TextStyle(fontSize: 11, color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  String _short(String iso) =>
      iso.length >= 10 ? iso.substring(5).replaceAll('-', '/') : iso;
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.values,
    required this.labels,
    required this.color,
  });

  final List<int?> values;
  final List<String> labels;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final max = values.whereType<int>().fold<int>(1, (a, b) => b > a ? b : a);
    return SizedBox(
      height: 118,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      values[i] == null ? '—' : _compact(values[i]!),
                      style: TextStyle(fontSize: 8, color: c.textTertiary),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      height: 72 *
                          ((values[i] ?? 0).clamp(0, max) /
                              (max == 0 ? 1 : max)),
                      constraints: const BoxConstraints(minHeight: 2),
                      decoration: BoxDecoration(
                        color: i == values.length - 1
                            ? color
                            : color.withValues(alpha: 0.55),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      labels[i],
                      style: TextStyle(fontSize: 8, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _compact(int value) {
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
}
