import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import 'settings_common.dart';

/// Token 统计（网页端「用量统计」），与原生 UsageScreen.kt 1:1。
///
/// 接口：GET /api/usage/summary?window=&granularity=（usage.py::user_summary）
///   window      today | yesterday | last_7d | last_30d | all
///   granularity total | by_day | by_agent | by_model | by_user
///
/// 返回体字段是实测的：input_tokens / cache_read_tokens / output_tokens /
/// reasoning_tokens / total_tokens / model_calls / turns / cache_hit_percent，
/// 分桶在 buckets[]（key + label + 同样的字段）。不要照猜的字段名写。
class UsageScreen extends ConsumerStatefulWidget {
  const UsageScreen({super.key});

  @override
  ConsumerState<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends ConsumerState<UsageScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));

  int _window = 2;
  int _granularity = 0;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  static const List<(String, String)> _windows = [
    ('today', '今天'),
    ('last_7d', '7 天'),
    ('last_30d', '30 天'),
    ('all', '全部'),
  ];

  static const List<(String, String)> _grans = [
    ('by_day', '按天'),
    ('by_model', '按模型'),
    ('by_agent', '按专家'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _data = null;
    });
    final res = await _hub.usageSummary(
      _windows[_window].$1,
      _grans[_granularity].$1,
    );
    if (!mounted) return;
    final obj = res.ok ? jsonObj(res.body) : null;
    if (!res.ok || obj == null) {
      setState(() {
        _loading = false;
        _error = res.ok ? '返回的不是对象：${_clip(res.body)}' : reasonOf(res);
      });
      return;
    }
    setState(() {
      _loading = false;
      _data = obj;
    });
  }

  void _selectWindow(int i) {
    if (_window == i) return;
    setState(() => _window = i);
    _load();
  }

  void _selectGranularity(int i) {
    if (_granularity == i) return;
    setState(() => _granularity = i);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: 'Token 统计',
      subtitle: '它花了多少',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '数字来自服务端 usage_log 台账，含缓存读写。缓存命中率高说明上下文被复用了，不等于浪费。',
      children: [
        _SegmentedRow(
          labels: [for (final w in _windows) w.$2],
          selected: _window,
          onSelect: _selectWindow,
        ),
        _SegmentedRow(
          labels: [for (final g in _grans) g.$2],
          selected: _granularity,
          onSelect: _selectGranularity,
        ),
        if (_loading)
          const LoadingBlock()
        else if (_error != null)
          ErrorBlock(reason: _error!, onRetry: _load)
        else
          ..._ready(_data!),
      ],
    );
  }

  List<Widget> _ready(Map<String, dynamic> o) {
    final raw = o['buckets'];
    final buckets = raw is List
        ? raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false)
        : const <Map<String, dynamic>>[];
    var maxTotal = 0;
    for (final b in buckets) {
      final total = _int(b['total_tokens']);
      if (total > maxTotal) maxTotal = total;
    }
    return [
      _SummaryCard(data: o),
      _CacheCard(data: o),
      SectionHeader(
        title: '${_grans[_granularity].$2}明细',
        trailing: '${buckets.length} 组',
      ),
      if (buckets.isEmpty)
        const EmptyHint(text: '这个区间没有调用记录')
      else
        for (final b in buckets) _BucketRow(bucket: b, maxTotal: maxTotal),
    ];
  }
}

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

String _clip(String body) => body.length > 80 ? body.substring(0, 80) : body;

/// 与原生 SegmentedRow 一致：整行铺满的深色槽 + 选中项白底。
class _SegmentedRow extends StatelessWidget {
  const _SegmentedRow({
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.bgSecondary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Pressable(
                scaleDown: 1.0,
                onTap: () => onSelect(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == i ? c.bgPrimary : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected == i
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: selected == i ? c.textPrimary : c.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final start = _int(data['range_start']);
    final end = _int(data['range_end']);
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            fmtCount(_int(data['total_tokens'])),
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          Text(
            '总 token',
            style: TextStyle(fontSize: 11, color: c.textTertiary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  label: '输入',
                  value: fmtCount(_int(data['input_tokens'])),
                ),
              ),
              Expanded(
                child: _StatCell(
                  label: '输出',
                  value: fmtCount(_int(data['output_tokens'])),
                ),
              ),
              Expanded(
                child: _StatCell(
                  label: '推理',
                  value: fmtCount(_int(data['reasoning_tokens'])),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  label: '调用',
                  value: '${_int(data['model_calls'])}',
                ),
              ),
              Expanded(
                child: _StatCell(label: '轮次', value: '${_int(data['turns'])}'),
              ),
              Expanded(
                child: _StatCell(
                  label: '每轮均',
                  value: fmtCount(_int(data['avg_per_turn'])),
                ),
              ),
            ],
          ),
          if (start > 0 && end > 0) ...[
            const SizedBox(height: 10),
            Text(
              '区间 ${fmtTime(start)} ~ ${fmtTime(end)}',
              style: TextStyle(fontSize: 10, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: c.textPrimary,
          ),
        ),
        Text(label, style: TextStyle(fontSize: 10, color: c.textTertiary)),
      ],
    );
  }
}

class _CacheCard extends StatelessWidget {
  const _CacheCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final rate = _int(data['cache_hit_percent']);
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '缓存命中',
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
              const Spacer(),
              Text(
                '$rate%',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.brand,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ThinProgress(progress: rate / 100, color: c.brand),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  label: '读缓存',
                  value: fmtCount(_int(data['cache_read_tokens'])),
                ),
              ),
              Expanded(
                child: _StatCell(
                  label: '写缓存',
                  value: fmtCount(_int(data['cache_write_tokens'])),
                ),
              ),
              Expanded(
                child: _StatCell(
                  label: '未命中',
                  value: fmtCount(_int(data['uncached_input_tokens'])),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BucketRow extends StatelessWidget {
  const _BucketRow({required this.bucket, required this.maxTotal});

  final Map<String, dynamic> bucket;
  final int maxTotal;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final total = _int(bucket['total_tokens']);
    final ratio = maxTotal > 0 ? total / maxTotal : 0.0;
    final label = strOf(bucket, const ['label', 'key']);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.isEmpty ? '—' : label,
                  style: TextStyle(fontSize: 12, color: c.textPrimary),
                ),
              ),
              Text(
                fmtCount(total),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ThinProgress(progress: ratio, color: c.warningText, height: 3),
          const SizedBox(height: 6),
          Text(
            '调 ${_int(bucket['model_calls'])} 次 · '
            '${_int(bucket['turns'])} 轮 · '
            '输出 ${fmtCount(_int(bucket['output_tokens']))}',
            style: TextStyle(fontSize: 10, color: c.textTertiary),
          ),
        ],
      ),
    );
  }
}
