import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

class ConnectorsScreen extends ConsumerStatefulWidget {
  const ConnectorsScreen({super.key});

  @override
  ConsumerState<ConnectorsScreen> createState() => _ConnectorsScreenState();
}

class _ConnectorsScreenState extends ConsumerState<ConnectorsScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  List<Map<String, dynamic>> _instances = const [];
  List<Map<String, dynamic>> _catalog = const [];
  bool _loading = true;
  String? _error;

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
    final instances = await _api.listInstances();
    final catalog = await _api.getCatalog();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _instances = instances.ok ? (jsonList(instances.body) ?? const []) : const [];
      _catalog = catalog.ok ? (jsonList(catalog.body) ?? const []) : const [];
      if (!instances.ok && !catalog.ok) _error = reasonOf(instances);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SubPage(
      title: '连接器',
      subtitle: '外部服务接入',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '新增连接要授权外部账号，请在网页端完成。',
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null) ...[
          SectionHeader(title: '已连接', trailing: '${_instances.length} 个'),
          const SizedBox(height: 8),
          if (_instances.isEmpty)
            const EmptyHint(text: '还没有已连接的实例。')
          else
            for (final item in _instances)
              OctopCard(
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: c.brand.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.hub_outlined,
                        size: 18,
                        color: c.brand,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name(item),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: c.textPrimary,
                            ),
                          ),
                          if (_desc(item).isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              _desc(item),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: c.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (item['enabled'] == true)
                      Tag(text: '启用', color: c.success),
                  ],
                ),
              ),
          const SizedBox(height: 14),
          SectionHeader(title: '可连接目录', trailing: '${_catalog.length} 个'),
          const SizedBox(height: 8),
          if (_catalog.isEmpty)
            const EmptyHint(text: '目录为空。')
          else
            for (final item in _catalog)
              OctopCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name(item),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: c.textPrimary,
                      ),
                    ),
                    if (_desc(item).isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        _desc(item),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: c.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
        ],
      ],
    );
  }

  String _name(Map<String, dynamic> item) {
    for (final key in ['name', 'title', 'label', 'id', 'slug']) {
      final value = '${item[key] ?? ''}'.trim();
      if (value.isNotEmpty && value != 'null') return value;
    }
    return '—';
  }

  String _desc(Map<String, dynamic> item) {
    for (final key in ['description', 'desc', 'summary']) {
      final value = '${item[key] ?? ''}'.trim();
      if (value.isNotEmpty && value != 'null') return value;
    }
    return '';
  }
}
