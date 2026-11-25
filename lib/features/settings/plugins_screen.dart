import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import 'settings_common.dart';

class PluginsScreen extends ConsumerStatefulWidget {
  const PluginsScreen({super.key});

  @override
  ConsumerState<PluginsScreen> createState() => _PluginsScreenState();
}

class _PluginsScreenState extends ConsumerState<PluginsScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  List<Map<String, dynamic>> _installed = const [];
  List<Map<String, dynamic>> _market = const [];
  bool _loading = true;
  String? _error;
  String? _busy;
  bool _showMarket = false;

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
    final installed = await _hub.plugins();
    final market = await _hub.pluginMarket();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _installed = installed.ok ? (jsonList(installed.body) ?? const []) : const [];
      _market = market.ok ? (jsonList(market.body) ?? const []) : const [];
      if (!installed.ok && !market.ok) _error = reasonOf(installed);
    });
  }

  Future<void> _toggle(Map<String, dynamic> plugin) async {
    final id = '${plugin['id'] ?? plugin['plugin_id'] ?? ''}';
    if (id.isEmpty) return;
    setState(() => _busy = id);
    final res = await _hub.setPluginEnabled(id, !(plugin['enabled'] == true));
    if (!mounted) return;
    setState(() => _busy = null);
    if (res.ok) {
      await _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(reasonOf(res))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final items = _showMarket ? _market : _installed;
    return SubPage(
      title: '插件管理',
      subtitle: '给本体装的本事',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '插件由本体加载；手机端只做启停和查看。',
      children: [
        Row(
          children: [
            _Segment(
              label: '已安装 ${_installed.length}',
              selected: !_showMarket,
              onTap: () => setState(() => _showMarket = false),
            ),
            const SizedBox(width: 8),
            _Segment(
              label: '市场 ${_market.length}',
              selected: _showMarket,
              onTap: () => setState(() => _showMarket = true),
            ),
          ],
        ),
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null && items.isEmpty)
          EmptyHint(text: _showMarket ? '市场里没有插件。' : '还没有安装插件。'),
        for (final item in items)
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _nameOf(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    if (_showMarket)
                      Tag(text: '市场', color: c.info)
                    else
                      Switch(
                        value: item['enabled'] == true,
                        onChanged: _busy == _idOf(item)
                            ? null
                            : (_) => _toggle(item),
                        activeThumbColor: c.onBrand,
                        activeTrackColor: c.brand,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  _descOf(item),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: c.textTertiary),
                ),
                if ('${item['version'] ?? ''}'.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Tag(text: 'v${item['version']}', color: c.textTertiary),
                ],
              ],
            ),
          ),
      ],
    );
  }

  String _idOf(Map<String, dynamic> p) =>
      '${p['id'] ?? p['plugin_id'] ?? ''}';

  String _nameOf(Map<String, dynamic> p) {
    for (final key in ['name', 'title', 'plugin_name', 'id']) {
      final v = '${p[key] ?? ''}'.trim();
      if (v.isNotEmpty && v != 'null') return v;
    }
    return _idOf(p);
  }

  String _descOf(Map<String, dynamic> p) {
    for (final key in ['description', 'desc', 'summary']) {
      final v = '${p[key] ?? ''}'.trim();
      if (v.isNotEmpty && v != 'null') return v;
    }
    return '';
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.brand.withValues(alpha: 0.13) : c.surfaceSunken,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? c.brand : c.borderInput,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? c.brand : c.textSecondary,
          ),
        ),
      ),
    );
  }
}
