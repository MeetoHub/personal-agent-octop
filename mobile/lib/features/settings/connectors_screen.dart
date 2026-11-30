import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

/// 连接器（网页端「连接器」）。手机端只读，授权/填密钥在网页端完成。
///
/// GET /api/connector-instances 已连接实例
/// GET /api/connectors/catalog   可连接目录
/// 页面状态只依赖这两个 GET，不做 POST/PATCH。
class ConnectorsScreen extends ConsumerStatefulWidget {
  const ConnectorsScreen({super.key});

  @override
  ConsumerState<ConnectorsScreen> createState() => _ConnectorsScreenState();
}

class _ConnectorsScreenState extends ConsumerState<ConnectorsScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));

  List<Map<String, dynamic>>? _instances;
  List<Map<String, dynamic>>? _catalog;
  bool _instancesLoading = true;
  bool _catalogLoading = true;
  String? _instancesError;
  String? _catalogError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _instancesLoading = true;
      _catalogLoading = true;
      _instances = null;
      _catalog = null;
      _instancesError = null;
      _catalogError = null;
    });
    final results = await Future.wait([
      _api.listInstances(),
      _api.getCatalog(),
    ]);
    if (!mounted) return;
    final instances = results[0];
    final catalog = results[1];
    setState(() {
      _instancesLoading = false;
      _catalogLoading = false;
      _instances = null;
      _catalog = null;

      if (!instances.ok) {
        _instancesError = reasonOf(instances);
      } else {
        final list = jsonList(instances.body);
        if (list == null) {
          _instancesError = '返回的不是列表：${_take(instances.body, 80)}';
        } else {
          _instances = list;
        }
      }

      if (!catalog.ok) {
        _catalogError = reasonOf(catalog);
      } else {
        final list = jsonList(catalog.body);
        if (list == null) {
          _catalogError = '返回的不是列表：${_take(catalog.body, 80)}';
        } else {
          _catalog = list;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final instances = _instances;
    final catalog = _catalog;
    final connected = instances?.length;
    final available = catalog != null
        ? _catalogKindCount(catalog, instances ?? const [])
        : null;

    return SubPage(
      title: '连接器',
      subtitle: '它伸手能碰到哪些外部服务',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '手机端只读。连接 / 授权需要跳转登录或填密钥，请用网页端完成。',
      children: [
        Column(
          children: [
            _OverviewCard(connected: connected, available: available),
            const SizedBox(height: 10),
          ],
        ),
        _SectionCard(
          glyph: HubGlyph.connector,
          title: '已连接服务',
          description: '这些外部服务已经授权给本体；手机端只展示状态，不做断开。',
          trailing: instances != null ? '${instances.length} 个' : null,
          children: [
            if (_instancesLoading)
              const _LoadingRow(text: '正在读取已连接服务…')
            else if (_instancesError != null)
              _ErrorRow(reason: _instancesError!, onRetry: _load)
            else if (instances != null)
              if (instances.isEmpty)
                const _EmptyRow(text: '还没有连接任何外部服务')
              else
                for (var i = 0; i < instances.length; i++) ...[
                  if (i > 0) const _Divider(),
                  _InstanceCard(instance: instances[i]),
                ],
          ],
        ),
        const SizedBox(height: 10),
        _SectionCard(
          glyph: HubGlyph.cloud,
          title: '可连接目录',
          description: '目录列出可授权的外部服务；连接与授权请到网页端完成。',
          trailing: instances != null && catalog != null
              ? '${_catalogKindCount(catalog, instances)} 个未连'
              : null,
          children: [
            if (_catalogLoading)
              const _LoadingRow(text: '正在读取服务目录…')
            else if (_catalogError != null)
              _ErrorRow(reason: _catalogError!, onRetry: _load)
            else if (catalog != null)
              if (catalog.isEmpty)
                const _EmptyRow(text: '目录为空或暂时读取不到')
              else
                for (var i = 0; i < catalog.length; i++) ...[
                  if (i > 0) const _Divider(),
                  _CatalogCard(item: catalog[i]),
                ],
          ],
        ),
        Column(
          children: [
            const SizedBox(height: 10),
            const _ReadonlyHint(text: '连接、授权与密钥填写需要网页端跳转；这里不会保存任何凭据。'),
          ],
        ),
      ],
    );
  }
}

String _take(String value, int max) =>
    value.length > max ? value.substring(0, max) : value;

int _catalogKindCount(
  List<Map<String, dynamic>> catalog,
  List<Map<String, dynamic>> connected,
) {
  final kinds = <String>{
    for (final item in connected)
      if ('${item['kind'] ?? ''}'.trim().isNotEmpty)
        '${item['kind'] ?? ''}'.trim(),
  };
  return catalog
      .where((item) => !kinds.contains('${item['kind'] ?? ''}'.trim()))
      .length;
}

String _categoryLabel(String category) {
  switch (category.toLowerCase()) {
    case 'office':
      return '办公协作';
    case 'knowledge':
      return '知识库';
    case 'travel':
      return '出行';
    case 'media':
      return '影音媒体';
    case 'productivity':
      return '效率工具';
    case 'professional':
      return '专业服务';
    case 'self_hosted':
      return '自托管';
    default:
      return category;
  }
}

String _authLabel(String auth) {
  switch (auth.toLowerCase()) {
    case 'personal_token':
      return '个人令牌';
    case 'api_key':
      return 'API Key';
    case 'oauth':
      return 'OAuth';
    case '':
      return '无需授权';
    default:
      return auth;
  }
}

int _intVal(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

// ────────────────────────── 概览 ──────────────────────────

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.connected, required this.available});

  final int? connected;
  final int? available;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.bgSecondary,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Center(
                  child: HubIcon(HubGlyph.connector, color: c.brand, size: 22),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '连接概览',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      '本页只读 · 连接与授权请用网页端',
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Tag(
                text: '已连接 ${connected ?? '…'}',
                color: connected == null || connected == 0
                    ? c.textTertiary
                    : c.success,
              ),
              const SizedBox(width: 8),
              Tag(text: '可连接 ${available ?? '…'}', color: c.brand),
            ],
          ),
        ],
      ),
    );
  }
}

// ────────────────────────── 分节卡片 ──────────────────────────

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.glyph,
    required this.title,
    required this.description,
    required this.children,
    this.trailing,
  });

  final HubGlyph glyph;
  final String title;
  final String description;
  final String? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.bgSecondary,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(child: HubIcon(glyph, color: c.brand, size: 18)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.brand,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 11,
                        height: 16 / 11,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Text(
                  trailing!,
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

// ────────────────────────── 实例 / 目录行 ──────────────────────────

class _InstanceCard extends StatelessWidget {
  const _InstanceCard({required this.instance});

  final Map<String, dynamic> instance;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final kind = strOf(instance, ['kind', 'type', 'provider']);
    final status = strOf(instance, ['status', 'state']);
    final lower = status.toLowerCase();
    final okStatus = lower == 'active' || lower == 'connected' || lower == 'ok';
    final emoji = strOf(instance, ['emoji', 'icon']);
    final name = strOf(instance, ['name', 'title']);
    final desc = strOf(instance, ['description', 'desc']);
    final updated = fmtTime(_intVal(instance['updated_at']));
    final meta = <String>[
      if (kind.isNotEmpty) kind,
      if (instance['is_default'] == true) '默认打开',
      if (instance['is_shared'] == true) '共享',
      instance['has_credentials'] == true ? '已存凭据' : '无凭据',
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.success.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                emoji.isEmpty ? '🔗' : emoji,
                style: TextStyle(fontSize: 17, color: c.textPrimary),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name.isNotEmpty
                            ? name
                            : (kind.isNotEmpty ? kind : '未命名连接'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tag(
                      text: status.isNotEmpty
                          ? status
                          : (okStatus ? '已连接' : '未知'),
                      color: okStatus ? c.success : c.textTertiary,
                    ),
                  ],
                ),
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 11,
                      height: 15 / 11,
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  meta.join(' · '),
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
                const SizedBox(height: 2),
                Text(
                  '更新于 $updated',
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final kind = strOf(item, ['kind', 'id']);
    final name = strOf(item, ['name', 'title']);
    final desc = strOf(item, ['description', 'desc']);
    final category = _categoryLabel(strOf(item, ['category']));
    final meta = <String>[
      if (category.isNotEmpty) category,
      if (kind.isNotEmpty) '$kind · ${_authLabel(strOf(item, ['auth_kind']))}',
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.bgSecondary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: HubIcon(HubGlyph.cloud, color: c.brand, size: 18),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name.isNotEmpty ? name : kind,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tag(text: '未连接', color: c.textTertiary),
                  ],
                ),
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 11,
                      height: 15 / 11,
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  meta.join(' · '),
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────── 状态行 ──────────────────────────

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(height: 1, color: context.octop.bgSecondary);
  }
}

class _LoadingRow extends StatelessWidget {
  const _LoadingRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.brand),
          ),
          const SizedBox(width: 10),
          Text(text, style: TextStyle(fontSize: 12, color: c.textSecondary)),
        ],
      ),
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.reason, required this.onRetry});

  final String reason;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '读取失败：$reason',
            style: TextStyle(fontSize: 12, height: 17 / 12, color: c.danger),
          ),
          const SizedBox(height: 8),
          PillButton(text: '重试', filled: false, onTap: onRetry),
        ],
      ),
    );
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.bgSecondary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: HubIcon(HubGlyph.cloud, color: c.textTertiary, size: 18),
            ),
          ),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 12, color: c.textTertiary)),
        ],
      ),
    );
  }
}

class _ReadonlyHint extends StatelessWidget {
  const _ReadonlyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.bgSecondary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          HubIcon(HubGlyph.storage, color: c.textTertiary, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 10,
                height: 16 / 10,
                color: c.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
