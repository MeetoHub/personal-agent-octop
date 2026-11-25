import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import 'settings_common.dart';

class UsageScreen extends ConsumerStatefulWidget {
  const UsageScreen({super.key});

  @override
  ConsumerState<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends ConsumerState<UsageScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  String _window = 'last_30d';
  String _granularity = 'by_day';
  Object? _data;
  bool _loading = true;
  String? _error;

  static const _windows = {
    'today': '今天',
    'yesterday': '昨天',
    'last_7d': '近 7 天',
    'last_30d': '近 30 天',
    'all': '全部',
  };

  static const _granularities = {
    'total': '总计',
    'by_day': '按天',
    'by_agent': '按智能体',
    'by_model': '按模型',
    'by_user': '按用户',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await _hub.usageSummary(_window, _granularity);
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _loading = false;
        _error = reasonOf(res);
      });
      return;
    }
    Object? data;
    try {
      data = jsonDecode(res.body);
    } catch (_) {
      data = null;
    }
    setState(() {
      _loading = false;
      _data = data;
      if (data == null) _error = '返回内容无法解析';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SubPage(
      title: 'Token 统计',
      subtitle: '它花了多少',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '统计由本体汇总；手机端只读。',
      children: [
        _Chips(
          values: _windows,
          selected: _window,
          onSelect: (v) {
            setState(() => _window = v);
            _load();
          },
        ),
        _Chips(
          values: _granularities,
          selected: _granularity,
          onSelect: (v) {
            setState(() => _granularity = v);
            _load();
          },
        ),
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null) ...[
          if (_data is Map)
            _Summary(data: Map<String, dynamic>.from(_data as Map), c: c)
          else if (_data is List)
            _List(items: (_data as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList())
          else
            const EmptyHint(text: '还没有用量数据。'),
        ],
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.data, required this.c});

  final Map<String, dynamic> data;
  final OctopColors c;

  @override
  Widget build(BuildContext context) {
    final scalars = <MapEntry<String, dynamic>>[];
    final structures = <MapEntry<String, dynamic>>[];
    for (final e in data.entries) {
      if (e.value is Map || e.value is List) {
        structures.add(e);
      } else {
        scalars.add(e);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (scalars.isNotEmpty)
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '汇总',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                for (final e in scalars)
                  KvRow(label: _label(e.key), value: '${e.value ?? '—'}'),
              ],
            ),
          ),
        for (final e in structures) ...[
          const SizedBox(height: 12),
          SectionHeader(title: _label(e.key)),
          const SizedBox(height: 8),
          if (e.value is List)
            _List(
              items: (e.value as List)
                  .whereType<Map>()
                  .map((x) => Map<String, dynamic>.from(x))
                  .toList(),
            )
          else
            OctopCard(
              child: Column(
                children: [
                  for (final x in (e.value as Map).entries)
                    KvRow(label: '${x.key}', value: '${x.value ?? '—'}'),
                ],
              ),
            ),
        ],
      ],
    );
  }

  String _label(String key) {
    return switch (key) {
      'total_tokens' || 'tokens' => '总 token',
      'prompt_tokens' => '输入 token',
      'completion_tokens' => '输出 token',
      'cached_tokens' => '缓存 token',
      'requests' => '请求数',
      'cost' => '费用',
      'days' => '按天',
      'agents' => '按智能体',
      'models' => '按模型',
      'users' => '按用户',
      _ => key,
    };
  }
}

class _List extends StatelessWidget {
  const _List({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    if (items.isEmpty) return const EmptyHint(text: '这个维度没有数据。');
    return Column(
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OctopCard(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _name(item),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _value(item),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.brand,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _name(Map<String, dynamic> item) {
    for (final key in ['date', 'agent_name', 'agent_id', 'model', 'user', 'name']) {
      final value = '${item[key] ?? ''}'.trim();
      if (value.isNotEmpty && value != 'null') return value;
    }
    return '—';
  }

  String _value(Map<String, dynamic> item) {
    for (final key in ['total_tokens', 'tokens', 'count', 'requests']) {
      final value = item[key];
      if (value is num) return '$value';
    }
    return '—';
  }
}

class _Chips extends StatelessWidget {
  const _Chips({
    required this.values,
    required this.selected,
    required this.onSelect,
  });

  final Map<String, String> values;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final e in values.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Pressable(
                onTap: () => onSelect(e.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selected == e.key
                        ? c.brand.withValues(alpha: 0.14)
                        : c.surfaceSunken,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: selected == e.key ? c.brand : c.borderInput,
                    ),
                  ),
                  child: Text(
                    e.value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected == e.key
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: selected == e.key ? c.brand : c.textSecondary,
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
