import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/api/octop_client.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

/// 技能包（网页端「技能包」）。
///
/// 接口：
///   GET  /api/agents/{agent_id}/skills        这个 agent 的全部技能（内置 + 工作区 + 包挂载）
///   GET  /api/skill-packages                  全局技能包列表
///   GET  /api/agents/{agent_id}/skill-packages 当前 agent 挂载了哪些包
///   POST /api/agents/{agent_id}/skills/{name}/enable|disable   开/关一个技能
///
/// 开关是安全的（只写自定义配置，不改技能文件），所以给真按钮；
/// 建包 / 装包要传文件或走 SkillHub 安装，这批不做。
class SkillsScreen extends ConsumerStatefulWidget {
  const SkillsScreen({super.key});

  @override
  ConsumerState<SkillsScreen> createState() => _SkillsScreenState();
}

/// 一份列表的三种状态；技能与技能包独立读取，切换分段不丢状态。
class _Feed {
  const _Feed.loading() : items = null, error = null;
  const _Feed.ready(this.items) : error = null;
  const _Feed.failed(this.error) : items = null;

  final List<Map<String, dynamic>>? items;
  final String? error;

  bool get loading => items == null && error == null;
}

class _SkillsScreenState extends ConsumerState<SkillsScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  _Feed _skills = const _Feed.loading();
  _Feed _packages = const _Feed.loading();
  List<String> _mounted = const [];
  int _segment = 0;
  String? _busy;
  String? _actionError;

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
        _skills = const _Feed.failed('还没选中 agent，先回专家页选一个');
        _packages = const _Feed.ready([]);
        _mounted = const [];
      });
      return;
    }
    setState(() {
      _skills = const _Feed.loading();
      _packages = const _Feed.loading();
    });

    final skillsRes = await _api.listSkills(agentId);
    final packagesRes = await _api.listSkillPackages();
    final mountsRes = await _api.listSkillPackageMounts(agentId);
    if (!mounted) return;

    var mountedIds = <String>[];
    if (mountsRes.ok) {
      final body = jsonObj(mountsRes.body);
      final ids = body?['package_ids'];
      if (ids is List) {
        mountedIds = [
          for (final id in ids)
            if ('$id'.trim().isNotEmpty && '$id' != 'null') '$id',
        ];
      }
    }

    setState(() {
      _skills = _feedFrom(skillsRes);
      _packages = _feedFrom(packagesRes);
      _mounted = mountedIds;
    });
  }

  _Feed _feedFrom(OctopResponse res) {
    if (!res.ok) return _Feed.failed(reasonOf(res));
    final list = jsonList(res.body);
    if (list == null) return _Feed.failed('返回的不是列表：${_take(res.body, 80)}');
    return _Feed.ready(list);
  }

  Future<void> _toggle(Map<String, dynamic> skill) async {
    final name = strOf(skill, const ['name', 'slug', 'id']);
    if (name.isEmpty) return;
    final enabled = skill['enabled'] == true;
    setState(() {
      _busy = name;
      _actionError = null;
    });
    final res = enabled
        ? await _api.disableSkill(_agentId, name)
        : await _api.enableSkill(_agentId, name);
    if (!mounted) return;
    setState(() => _busy = null);
    if (res.ok) {
      await _load();
    } else {
      setState(() => _actionError = reasonOf(res));
    }
  }

  @override
  Widget build(BuildContext context) {
    final skills = _skills;
    final packages = _packages;
    final chips = <String>[
      if (skills.items != null) '技能 ${skills.items!.length}',
      if (packages.items != null) '包 ${packages.items!.length}',
      if (_mounted.isNotEmpty) '已挂载 ${_mounted.length}',
    ];
    final section = _segment == 0 ? skills : packages;
    final trailing = section.items == null
        ? null
        : '${section.items!.length} ${_segment == 0 ? '项' : '个'}';

    return SubPage(
      title: '技能包',
      subtitle: '它会的本事',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '开关只影响这个 agent 用不用这项技能，不动技能文件本身。',
      children: [
        _SummaryCard(
          glyph: HubGlyph.skill,
          title: '按用途分成两份清单',
          description: '技能是运行时清单，技能包是可复用的分发单元；两段数据独立读取，切换不丢状态。',
          chips: chips,
        ),
        if (_actionError != null)
          _NoticeCard(
            text: _actionError!,
            onDismiss: () => setState(() => _actionError = null),
          ),
        _Segment(
          labels: const ['技能', '技能包'],
          selected: _segment,
          onSelect: (index) => setState(() => _segment = index),
        ),
        _SectionCard(
          glyph: HubGlyph.skill,
          title: _segment == 0 ? '可用技能' : '技能包目录',
          description: _segment == 0
              ? '这个 agent 实际能调用的每一项本事；内置与工作区技能也会出现在这里。'
              : '全局可复用的分发单元；标记为已挂载的包已出现在当前 agent 的技能清单里。',
          trailing: trailing,
          children: [
            if (section.loading)
              _LoadingRow(text: _segment == 0 ? '正在读取技能清单…' : '正在读取技能包目录…')
            else if (section.error != null)
              _ErrorRow(reason: section.error!, onRetry: _load)
            else if (section.items!.isEmpty)
              _EmptyRow(text: _segment == 0 ? '这个 agent 还没有可用技能' : '技能包目录还是空的')
            else
              for (var i = 0; i < section.items!.length; i++) ...[
                if (i > 0) const _Divider(),
                if (_segment == 0)
                  _SkillCard(
                    skill: section.items![i],
                    busy:
                        _busy ==
                        strOf(section.items![i], const ['name', 'slug', 'id']),
                    onToggle: () => _toggle(section.items![i]),
                  )
                else
                  _PackageCard(pack: section.items![i], mounted: _mounted),
              ],
          ],
        ),
        const _HintCard(text: '技能包目录和挂载关系由网页端维护；这里只展示结果，不会改动包文件。'),
      ],
    );
  }
}

String _take(String value, int max) =>
    value.length > max ? value.substring(0, max) : value;

int _intVal(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

// ────────────────────────── 概览 / 分段 / 分节 ──────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.glyph,
    required this.title,
    required this.description,
    required this.chips,
  });

  final HubGlyph glyph;
  final String title;
  final String description;
  final List<String> chips;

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
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final chip in chips) Tag(text: chip, color: c.brand),
              ],
            ),
          ],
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

// ────────────────────────── 技能 / 技能包行 ──────────────────────────

class _SkillCard extends StatelessWidget {
  const _SkillCard({
    required this.skill,
    required this.busy,
    required this.onToggle,
  });

  final Map<String, dynamic> skill;
  final bool busy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final name = strOf(skill, const ['name', 'slug', 'id']);
    final enabled = skill['enabled'] == true;
    final kind = switch (strOf(skill, const ['kind'])) {
      'builtin' => '内置',
      'package' => '技能包',
      'workspace' => '工作区',
      final other => other.isEmpty ? '技能' : other,
    };
    final desc = strOf(skill, const ['description']);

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
                HubGlyph.skill,
                color: enabled ? c.success : c.textTertiary,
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
                        desc.isNotEmpty ? desc : name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (busy)
                      Text(
                        '处理中…',
                        style: TextStyle(fontSize: 10, color: c.textTertiary),
                      )
                    else
                      Tag(
                        text: enabled ? '已启用' : '已停用',
                        color: enabled ? c.success : c.textTertiary,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$name · $kind',
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          PillButton(
            text: enabled ? '停用' : '启用',
            filled: !enabled,
            onTap: busy ? null : onToggle,
          ),
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.pack, required this.mounted});

  final Map<String, dynamic> pack;
  final List<String> mounted;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final id = strOf(pack, const ['id', 'skill_package_id']);
    final isMounted = mounted.contains(id);
    final name = strOf(pack, const ['name']);
    final desc = strOf(pack, const ['description']);
    final skillCount = _intVal(pack['skill_count']);
    final createdBy = strOf(pack, const ['created_by']);
    final meta = '$skillCount 项技能 · 创建者 ${createdBy.isEmpty ? '—' : createdBy}';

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
                HubGlyph.library,
                color: isMounted ? c.brand : c.textTertiary,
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
                    if (isMounted) Tag(text: '已挂载', color: c.brand),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  desc.isNotEmpty ? desc : meta,
                  style: TextStyle(
                    fontSize: 11,
                    height: 15 / 11,
                    color: desc.isNotEmpty ? c.textSecondary : c.textTertiary,
                  ),
                ),
                if (desc.isNotEmpty) ...[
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
        color: c.danger.withValues(alpha: 0.06),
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

/// 操作反馈条：只显示一句话 + 关闭，不替换整页内容。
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
            text,
            style: TextStyle(fontSize: 12, height: 17 / 12, color: c.danger),
          ),
          const SizedBox(height: 6),
          PillButton(text: '关闭', filled: false, onTap: onDismiss),
        ],
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.text});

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
      child: Text(
        text,
        style: TextStyle(fontSize: 10, height: 16 / 10, color: c.textSecondary),
      ),
    );
  }
}
