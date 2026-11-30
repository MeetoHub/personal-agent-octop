import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

class ChannelsScreen extends ConsumerStatefulWidget {
  const ChannelsScreen({super.key});

  @override
  ConsumerState<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends ConsumerState<ChannelsScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  List<Map<String, dynamic>>? _items;
  String? _error;
  bool _loading = true;
  String? _busy;
  String? _message;
  bool _messageIsError = false;

  String get _agentId => ref.read(workspaceProvider).activeAgentId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final agentId = _agentId;
    if (agentId.isEmpty) {
      setState(() {
        _loading = false;
        _error = '还没选中 agent，先回专家页选一个';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await _api.listChannels(agentId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!res.ok) {
        _error = reasonOf(res);
        _items = null;
      } else {
        _items = jsonList(res.body) ?? const [];
        if (jsonList(res.body) == null) {
          _error = '返回的不是列表：${res.body.length > 80 ? res.body.substring(0, 80) : res.body}';
        }
      }
    });
  }

  Future<void> _toggle(Map<String, dynamic> ch) async {
    final id = '${ch['id'] ?? ch['channel_id'] ?? ''}';
    if (id.isEmpty) return;
    setState(() {
      _busy = id;
      _message = null;
    });
    final res = await _api.patchChannel(_agentId, id, {
      'enabled': !(ch['enabled'] == true),
    });
    if (!mounted) return;
    setState(() {
      _busy = null;
      _messageIsError = !res.ok;
      _message = res.ok ? '已更新通道开关' : reasonOf(res);
    });
    if (res.ok) await _load();
  }

  Future<void> _test(Map<String, dynamic> ch) async {
    final id = '${ch['id'] ?? ch['channel_id'] ?? ''}';
    if (id.isEmpty) return;
    setState(() {
      _busy = id;
      _message = null;
    });
    final res = await _api.testChannel(_agentId, id, {});
    if (!mounted) return;
    setState(() {
      _busy = null;
      _messageIsError = !res.ok;
      _message = res.ok ? '探测已发出，结果以运行时状态为准' : reasonOf(res);
    });
    if (res.ok) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final items = _items ?? const <Map<String, dynamic>>[];
    final online = items.where((e) {
      final runtime = e['runtime'];
      return e['enabled'] == true &&
          runtime is Map &&
          runtime['connected'] == true;
    }).length;
    return SubPage(
      title: '通道',
      subtitle: '从哪里找它说话',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '开关只启用/停用通道；新增通道要扫码授权，请用网页端。',
      children: [
        OctopCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '已配置 ${items.length} 个',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '在线 $online 个 · 探测会实际发一次请求',
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              StatusDot(color: online > 0 ? c.success : c.textTertiary),
            ],
          ),
        ),
        if (_message != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: (_messageIsError ? c.danger : c.success)
                  .withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _message!,
              style: TextStyle(
                fontSize: 12,
                color: _messageIsError ? c.danger : c.success,
              ),
            ),
          ),
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null && items.isEmpty)
          const EmptyHint(text: '这个 agent 还没有配置通道'),
        for (final ch in items)
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusDot(
                      color: _connected(ch) ? c.success : c.textTertiary,
                      size: 7,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _nameOf(ch),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    Switch(
                      value: ch['enabled'] == true,
                      onChanged: _busy == _idOf(ch) ? null : (_) => _toggle(ch),
                      activeThumbColor: c.onBrand,
                      activeTrackColor: c.brand,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    _typeOf(ch),
                    if (ch['enabled'] != true) '已停用',
                    if (_connected(ch)) '在线',
                  ].where((e) => e.isNotEmpty).join(' · '),
                  style: TextStyle(fontSize: 11, color: c.textTertiary),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    PillButton(
                      text: _busy == _idOf(ch) ? '探测中…' : '探测',
                      filled: false,
                      onTap: _busy == _idOf(ch) ? null : () => _test(ch),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _idOf(Map<String, dynamic> ch) =>
      '${ch['id'] ?? ch['channel_id'] ?? ''}';

  String _nameOf(Map<String, dynamic> ch) {
    for (final key in ['name', 'title', 'channel_name', 'type', 'kind']) {
      final value = '${ch[key] ?? ''}'.trim();
      if (value.isNotEmpty && value != 'null') return value;
    }
    return _idOf(ch);
  }

  String _typeOf(Map<String, dynamic> ch) {
    for (final key in ['type', 'kind', 'provider']) {
      final value = '${ch[key] ?? ''}'.trim();
      if (value.isNotEmpty && value != 'null') return value;
    }
    return '';
  }

  bool _connected(Map<String, dynamic> ch) {
    final runtime = ch['runtime'];
    return runtime is Map && runtime['connected'] == true;
  }
}
