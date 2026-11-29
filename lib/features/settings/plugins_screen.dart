import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/api/octop_client.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

/// 插件（网页端「插件管理」）。
///
/// 接口：
///   GET   /api/plugins        已安装插件及其 tools / enabled / registration_error
///   GET   /api/plugins/market 市场插件（注册表同步后的列表）
///   PATCH /api/plugins/{id}   {"enabled": bool}  启停已安装插件
///
/// 安装/卸载涉及依赖与扫描目录，留给网页端；这里只做「启停」这种可逆操作。
class PluginsScreen extends ConsumerStatefulWidget {
  const PluginsScreen({super.key});

  @override
  ConsumerState<PluginsScreen> createState() => _PluginsScreenState();
}

/// 一份列表的三种状态；两份列表独立读取，某一份失败不影响另一份。
class _Feed {
  const _Feed.loading() : items = null, error = null;
  const _Feed.ready(this.items) : error = null;
  const _Feed.failed(this.error) : items = null;

  final List<Map<String, dynamic>>? items;
  final String? error;

  bool get loading => items == null && error == null;
}

class _PluginsScreenState extends ConsumerState<PluginsScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  _Feed _installed = const _Feed.loading();
  _Feed _market = const _Feed.loading();
  int _segment = 0;
  String? _busy;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _installed = const _Feed.loading();
      _market = const _Feed.loading();
    });
    final installedRes = await _hub.plugins();
    final marketRes = await _hub.pluginMarket();
    if (!mounted) return;
    setState(() {
      _installed = _feedFrom(installedRes);
      _market = _feedFrom(marketRes);
    });
  }

  _Feed _feedFrom(OctopResponse res) {
    if (!res.ok) return _Feed.failed(reasonOf(res));
    final list = jsonList(res.body);
    if (list == null) return _Feed.failed('返回的不是列表：${_take(res.body, 80)}');
    return _Feed.ready(list);
  }

  Future<void> _toggle(Map<String, dynamic> plugin) async {
    final id = strOf(plugin, const ['id']);
    if (id.isEmpty) return;
    final enabled = _flag(plugin, 'enabled');
    setState(() {
      _busy = id;
      _err = null;
    });
    final res = await _hub.setPluginEnabled(id, !enabled);
    if (!mounted) return;
    setState(() => _busy = null);
    if (res.ok) {
      await _load();
    } else {
      setState(() => _err = reasonOf(res));
    }
  }

  @override
  Widget build(BuildContext context) {
    final installed = _installed;
    final market = _market;
    final installedCount = installed.items?.length;
    final marketCount = market.items?.length;
    final marketInstalled = market.items
        ?.where((p) => _flag(p, 'installed'))
        .length;
    final section = _segment == 0 ? installed : market;
    final trailing = section.items == null
        ? null
        : '${section.items!.length} 个';

    return SubPage(
      title: '插件',
      subtitle: '给本体装的新本事',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '停用会让所有专家立刻用不了这个插件的工具，但随时能再打开。安装和卸载请用网页端。',
      children: [
        if (_err != null)
          _NoticeCard(
            text: _err!,
            onDismiss: () => setState(() => _err = null),
          ),
        _OverviewCard(
          glyph: HubGlyph.plugin,
          title: '插件能力一览',
          description: '已安装列表显示当前能被调用的工具；市场列表只用于发现，不在这里直接安装。',
          installedCount: installedCount,
          marketCount: marketCount,
        ),
        _Segment(
          labels: [
            '已安装 ${installedCount?.toString() ?? '-'}',
            '市场 ${marketInstalled?.toString() ?? '-'}',
          ],
          selected: _segment,
          onSelect: (index) => setState(() => _segment = index),
        ),
        _SectionCard(
          glyph: HubGlyph.plugin,
          title: _segment == 0 ? '当前可用插件' : '市场候选',
          description: _segment == 0
              ? '启停立即影响所有专家；带「未加载」标记的插件可能有依赖或注册错误。'
              : '这里展示注册表同步来的插件；标记为已安装的才出现在上方列表。',
          trailing: trailing,
          children: [
            if (section.loading)
              _LoadingRow(text: _segment == 0 ? '正在读取已安装插件…' : '正在读取市场列表…')
            else if (section.error != null)
              _ErrorRow(reason: section.error!, onRetry: _load)
            else if (section.items!.isEmpty)
              _EmptyRow(text: _segment == 0 ? '还没有安装插件' : '市场列表为空')
            else
              for (var i = 0; i < section.items!.length; i++) ...[
                if (i > 0) const _Divider(),
                if (_segment == 0)
                  _InstalledCard(
                    plugin: section.items![i],
                    busy: _busy == strOf(section.items![i], const ['id']),
                    onToggle: () => _toggle(section.items![i]),
                  )
                else
                  _MarketCard(plugin: section.items![i]),
              ],
          ],
        ),
        const _ReadonlyHint(text: '安装、卸载与依赖处理请用网页端；手机端不会改动插件目录。'),
      ],
    );
  }
}

String _take(String value, int max) =>
    value.length > max ? value.substring(0, max) : value;

bool _flag(Map<String, dynamic> map, String key, {bool fallback = false}) {
  final value = map[key];
  return value is bool ? value : fallback;
}

int _toolCount(Map<String, dynamic> plugin) {
  final tools = plugin['tools'];
  return tools is List ? tools.length : 0;
}

// ────────────────────────── 概览 / 分段 / 分节 ──────────────────────────

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.glyph,
    required this.title,
    required this.description,
    required this.installedCount,
    required this.marketCount,
  });

  final HubGlyph glyph;
  final String title;
  final String description;
  final int? installedCount;
  final int? marketCount;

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
                child: Center(child: HubIcon(glyph, color: c.brand, size: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              height: 18 / 12,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Tag(
                text: '已安装 ${installedCount?.toString() ?? '…'}',
                color: installedCount == 0 ? c.textTertiary : c.brand,
              ),
              Tag(
                text: '市场 ${marketCount?.toString() ?? '…'}',
                color: marketCount == 0 ? c.textTertiary : c.brand,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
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
      width: double.infinity,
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
                scaleDown: 0.99,
                onTap: () => onSelect(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == i ? c.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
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

// ────────────────────────── 插件行 ──────────────────────────

class _InstalledCard extends StatelessWidget {
  const _InstalledCard({
    required this.plugin,
    required this.busy,
    required this.onToggle,
  });

  final Map<String, dynamic> plugin;
  final bool busy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final id = strOf(plugin, const ['id']);
    final name = strOf(plugin, const ['name']);
    final enabled = _flag(plugin, 'enabled');
    final loaded = _flag(plugin, 'loaded', fallback: true);
    final version = strOf(plugin, const ['version']);
    final kind = strOf(plugin, const ['kind']);
    final desc = strOf(plugin, const ['description', 'desc']);
    final regError = strOf(plugin, const ['registration_error', 'error']);
    final meta = [
      if (id.isNotEmpty) id,
      if (version.isNotEmpty) 'v$version',
      if (kind.isNotEmpty) kind,
      '${_toolCount(plugin)} 个工具',
    ].join(' · ');

    final tagText = !enabled
        ? '已停用'
        : !loaded
        ? '未加载'
        : '运行中';
    final tagColor = !enabled
        ? c.textTertiary
        : !loaded
        ? c.warningText
        : c.success;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.bgSecondary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: HubIcon(
                HubGlyph.plugin,
                color: enabled && loaded ? c.brand : c.textTertiary,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name.isNotEmpty ? name : id,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tag(text: tagText, color: tagColor),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  desc.isNotEmpty ? desc : '（无描述）',
                  style: TextStyle(
                    fontSize: 11,
                    height: 15 / 11,
                    color: desc.isNotEmpty ? c.textSecondary : c.textTertiary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  meta,
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
                if (regError.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '注册失败：$regError',
                    style: TextStyle(
                      fontSize: 10,
                      height: 14 / 10,
                      color: c.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (busy)
            Text('处理中…', style: TextStyle(fontSize: 10, color: c.textTertiary))
          else
            PillButton(
              text: enabled ? '停用' : '启用',
              filled: !enabled,
              onTap: onToggle,
            ),
        ],
      ),
    );
  }
}

class _MarketCard extends StatelessWidget {
  const _MarketCard({required this.plugin});

  final Map<String, dynamic> plugin;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final id = strOf(plugin, const ['id']);
    final name = strOf(plugin, const ['name']);
    final desc = strOf(plugin, const ['description', 'desc']);
    final version = strOf(plugin, const ['version']);
    final group = strOf(plugin, const ['group']);
    final kind = strOf(plugin, const ['kind']);
    final hasUpdate = _flag(plugin, 'has_update');
    final installed = _flag(plugin, 'installed');
    final meta = [
      if (version.isNotEmpty) 'v$version',
      if (group.isNotEmpty) group,
      if (kind.isNotEmpty) kind,
    ].join(' · ');

    final tagText = hasUpdate
        ? '可更新'
        : installed
        ? '已安装'
        : '未安装';
    final tagColor = hasUpdate
        ? c.brand
        : installed
        ? c.success
        : c.textTertiary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.bgSecondary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: HubIcon(HubGlyph.app, color: c.brand, size: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name.isNotEmpty ? name : id,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tag(text: tagText, color: tagColor),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  desc.isNotEmpty ? desc : '（无描述）',
                  style: TextStyle(
                    fontSize: 11,
                    height: 15 / 11,
                    color: desc.isNotEmpty ? c.textSecondary : c.textTertiary,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    meta,
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
                ],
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
              child: HubIcon(HubGlyph.storage, color: c.textTertiary, size: 18),
            ),
          ),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 12, color: c.textTertiary)),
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

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.text, required this.onDismiss});

  final String text;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '操作失败：$text',
            style: TextStyle(fontSize: 12, height: 17 / 12, color: c.danger),
          ),
          const SizedBox(height: 6),
          PillButton(text: '关闭', filled: false, onTap: onDismiss),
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
