import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/api/octop_api.dart';
import '../../core/api/octop_client.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

typedef SettingsLoader = Future<OctopResponse> Function(
  OctopApi api,
  HubApi hub,
);

/// 只读二级页的通用骨架：拉一个接口，列表或对象都能画。
class SettingsJsonScreen extends ConsumerStatefulWidget {
  const SettingsJsonScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.loader,
    this.note,
    this.emptyText = '暂无数据',
    this.asList = false,
  });

  final String title;
  final String subtitle;
  final SettingsLoader loader;
  final String? note;
  final String emptyText;
  final bool asList;

  @override
  ConsumerState<SettingsJsonScreen> createState() =>
      _SettingsJsonScreenState();
}

class _SettingsJsonScreenState extends ConsumerState<SettingsJsonScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  Object? _data;
  String? _error;
  bool _loading = true;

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
    try {
      final res = await widget.loader(_api, _hub);
      if (!mounted) return;
      if (!res.ok) {
        setState(() {
          _loading = false;
          _error = reasonOf(res);
        });
        return;
      }
      Object? value;
      try {
        value = res.body.trim().isEmpty ? null : jsonDecodeAny(res.body);
      } catch (_) {
        value = null;
      }
      setState(() {
        _loading = false;
        _data = value;
        if (value == null) _error = '返回内容无法解析。';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final data = _data;
    return SubPage(
      title: widget.title,
      subtitle: widget.subtitle,
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: widget.note,
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null) ...[
          if (widget.asList)
            ..._buildList(data)
          else
            ..._buildObject(data, c),
        ],
      ],
    );
  }

  List<Widget> _buildList(Object? data) {
    final items = data is List
        ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    if (items.isEmpty) return [EmptyHint(text: widget.emptyText)];
    return [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OctopCard(child: _itemCard(item)),
        ),
    ];
  }

  Widget _itemCard(Map<String, dynamic> item) {
    final c = context.octop;
    final title = _first(item, const ['name', 'title', 'label', 'id', 'slug']);
    final subtitle = _first(item, const [
      'description',
      'desc',
      'kind',
      'type',
      'provider',
      'status',
      'state',
    ]);
    final extra = <MapEntry<String, Object?>>[];
    for (final e in item.entries) {
      if (e.value == null || e.value is Map || e.value is List) continue;
      if (const {
        'name',
        'title',
        'label',
        'description',
        'desc',
        'kind',
        'type',
        'provider',
        'status',
        'state',
      }.contains(e.key)) {
        continue;
      }
      extra.add(e);
      if (extra.length >= 4) break;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title.isEmpty ? '未命名' : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: c.textPrimary,
                ),
              ),
            ),
            if (item['enabled'] is bool)
              Tag(
                text: item['enabled'] == true ? '已启用' : '已停用',
                color: item['enabled'] == true ? c.success : c.textTertiary,
              ),
          ],
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: c.textTertiary),
          ),
        ],
        if (extra.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final e in extra)
            KvRow(label: e.key, value: _scalar(e.value)),
        ],
      ],
    );
  }

  List<Widget> _buildObject(Object? data, OctopColors c) {
    if (data is! Map) {
      return [EmptyHint(text: widget.emptyText)];
    }
    final widgets = <Widget>[];
    final scalars = <MapEntry<String, Object?>>[];
    final structures = <MapEntry<String, Object?>>[];
    final map = <String, Object?>{
      for (final e in data.entries) '${e.key}': e.value,
    };
    for (final e in map.entries) {
      if (e.value is Map || e.value is List) {
        structures.add(e);
      } else {
        scalars.add(e);
      }
    }
    if (scalars.isNotEmpty) {
      widgets.add(
        KvCard(
          children: [
            for (final e in scalars)
              KvRow(label: e.key, value: _scalar(e.value)),
          ],
        ),
      );
    }
    for (final e in structures) {
      widgets.add(const SizedBox(height: 4));
      widgets.add(SectionTitle(text: e.key));
      widgets.add(
        KvCard(
          children: [
            if (e.value is List)
              KvRow(
                label: '数量',
                value: '${(e.value as List).length}',
              ),
            if (e.value is Map)
              for (final child in (e.value as Map).entries)
                KvRow(
                  label: '${child.key}',
                  value: _scalar(child.value),
                ),
            if (e.value is List)
              for (final child in (e.value as List).take(20))
                KvRow(
                  label: '·',
                  value: _scalar(child),
                ),
          ],
        ),
      );
    }
    if (widgets.isEmpty) return [EmptyHint(text: widget.emptyText)];
    return widgets;
  }

  String _first(Map<String, dynamic> item, List<String> keys) {
    for (final k in keys) {
      final value = '${item[k] ?? ''}'.trim();
      if (value.isNotEmpty && value != 'null') return value;
    }
    return '';
  }

  String _scalar(Object? value) {
    if (value == null) return '—';
    if (value is bool) return value ? '开启' : '关闭';
    if (value is String) return value;
    if (value is num) return '$value';
    return '$value';
  }
}

Object? jsonDecodeAny(String body) => jsonDecode(body);
