import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/api/octop_client.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

class StorageScreen extends ConsumerStatefulWidget {
  const StorageScreen({super.key});

  @override
  ConsumerState<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends ConsumerState<StorageScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  List<Map<String, dynamic>> _backends = const [];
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
    final OctopResponse res;
    try {
      res = await _hub.adminStorageBackends();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!res.ok) {
        _error = reasonOf(res);
        return;
      }
      final list = jsonList(res.body);
      if (list == null) {
        final body = res.body;
        final preview = body.length > 80 ? body.substring(0, 80) : body;
        _error = '返回的不是列表：$preview';
        return;
      }
      _backends = list;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SubPage(
      title: '存储后端',
      subtitle: '查看已配置的存储服务与连接状态',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '这里只展示已经启用的后端配置，修改存储请前往网页端管理后台。',
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null) ...[
          SectionHeader(
            title: '存储后端',
            trailing: '${_backends.length} 个配置',
          ),
          if (_backends.isEmpty)
            OctopCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '当前没有配置任何存储后端。',
                    style: TextStyle(fontSize: 13, color: c.textSecondary),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '在网页端管理后台添加对象存储后，会在这里同步显示。',
                    style: TextStyle(
                      fontSize: 11,
                      height: 16 / 11,
                      color: c.textTertiary,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final backend in _backends) _BackendCard(backend: backend),
        ],
      ],
    );
  }
}

class _BackendCard extends StatelessWidget {
  const _BackendCard({required this.backend});

  final Map<String, dynamic> backend;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final kindRaw = strOf(backend, ['kind']);
    final kind = kindRaw.isEmpty ? 'backend' : kindRaw;
    final enabled = _asBool(backend['enabled']);
    final name = strOf(backend, ['name']);
    final endpoint = strOf(backend, ['endpoint']);
    final bucket = strOf(backend, ['bucket']);
    final region = strOf(backend, ['region']);
    final accessKey = strOf(backend, ['access_key']);
    final note = strOf(backend, ['note']);
    final updated = _asInt(backend['updated_at']);
    final footer = [
      if (updated > 0) '更新于 ${fmtTime(updated)}',
      if (_asBool(backend['preview'])) '支持预览',
    ].join(' · ');

    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.bgSecondary,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  child: HubIcon(
                    HubGlyph.storage,
                    color: c.textSecondary,
                    size: 19,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? kind : name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      kind,
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              Tag(
                text: enabled ? '已启用' : '已停用',
                color: enabled ? c.success : c.textTertiary,
              ),
            ],
          ),
          const SizedBox(height: 13),
          Container(height: 1, color: c.borderPrimary),
          const SizedBox(height: 11),
          if (endpoint.isNotEmpty ||
              bucket.isNotEmpty ||
              region.isNotEmpty) ...[
            Text(
              '服务地址',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: 7),
            if (endpoint.isNotEmpty) _MetaLine(label: '端点', value: endpoint),
            if (bucket.isNotEmpty) _MetaLine(label: 'Bucket', value: bucket),
            if (region.isNotEmpty) _MetaLine(label: '区域', value: region),
          ],
          if (accessKey.isNotEmpty || note.isNotEmpty) ...[
            const SizedBox(height: 11),
            Text(
              '其他信息',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: 7),
            if (accessKey.isNotEmpty)
              _MetaLine(label: 'AccessKey', value: accessKey),
            if (note.isNotEmpty) _MetaLine(label: '备注', value: note),
          ],
          if (footer.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(height: 1, color: c.borderPrimary),
            const SizedBox(height: 9),
            Text(
              footer,
              style: TextStyle(fontSize: 10, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }

  static bool _asBool(dynamic value) => value == true || value == 'true';

  static int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 58,
            child: Text(
              label,
              style: TextStyle(fontSize: 11, color: c.textTertiary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 11, color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
