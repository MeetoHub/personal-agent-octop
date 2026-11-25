import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

class SkillsScreen extends ConsumerStatefulWidget {
  const SkillsScreen({super.key});

  @override
  ConsumerState<SkillsScreen> createState() => _SkillsScreenState();
}

class _SkillsScreenState extends ConsumerState<SkillsScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  List<Map<String, dynamic>> _skills = const [];
  List<Map<String, dynamic>> _packages = const [];
  Set<String> _mounted = const {};
  bool _loading = true;
  String? _error;
  String? _busy;
  bool _showPackages = false;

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
    final skills = await _api.listSkills(agentId);
    final packages = await _api.listSkillPackages();
    final mounts = await _api.listSkillPackageMounts(agentId);
    if (!mounted) return;
    var mountedIds = <String>{};
    if (mounts.ok) {
      final value = jsonObj(mounts.body);
      final ids = value?['package_ids'];
      if (ids is List) {
        mountedIds = ids.map((e) => '$e').where((e) => e.isNotEmpty).toSet();
      }
    }
    setState(() {
      _loading = false;
      _skills = skills.ok ? (jsonList(skills.body) ?? const []) : const [];
      _packages = packages.ok ? (jsonList(packages.body) ?? const []) : const [];
      _mounted = mountedIds;
      if (!skills.ok) _error = reasonOf(skills);
    });
  }

  Future<void> _toggle(Map<String, dynamic> skill) async {
    final name = _first(skill, const ['name', 'slug', 'id']);
    if (name.isEmpty) return;
    final enabled = skill['enabled'] == true;
    setState(() => _busy = name);
    final res = enabled
        ? await _api.disableSkill(_agentId, name)
        : await _api.enableSkill(_agentId, name);
    if (!mounted) return;
    setState(() => _busy = null);
    if (res.ok) {
      await _load();
    } else {
      setState(() => _error = reasonOf(res));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SubPage(
      title: '技能包',
      subtitle: '它会的本事',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '开关只影响这个 agent 用不用这项技能，不动技能文件本身。',
      children: [
        OctopCard(
          child: Row(
            children: [
              HubIcon(HubGlyph.skill, color: c.brand, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '技能 ${_skills.length} · 包 ${_packages.length} · 已挂载 ${_mounted.length}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '技能是运行时清单，技能包是可复用的分发单元。',
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            _Segment(
              label: '技能',
              selected: !_showPackages,
              onTap: () => setState(() => _showPackages = false),
            ),
            const SizedBox(width: 8),
            _Segment(
              label: '技能包',
              selected: _showPackages,
              onTap: () => setState(() => _showPackages = true),
            ),
          ],
        ),
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null) ...[
          if (!_showPackages) ...[
            if (_skills.isEmpty)
              const EmptyHint(text: '这个 agent 还没有可用技能')
            else
              Glass(
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < _skills.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            color: c.borderSecondary,
                            indent: 58,
                            endIndent: 14,
                          ),
                        _SkillRow(
                          skill: _skills[i],
                          busy: _busy == _first(_skills[i], const ['name', 'slug', 'id']),
                          onToggle: () => _toggle(_skills[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ] else ...[
            if (_packages.isEmpty)
              const EmptyHint(text: '技能包目录还是空的')
            else
              for (final pack in _packages)
                OctopCard(
                  child: Row(
                    children: [
                      HubIcon(HubGlyph.skill, color: c.brand, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _first(pack, const ['name', 'title', 'id']),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: c.textPrimary,
                              ),
                            ),
                            if (_first(pack, const ['description', 'desc'])
                                .isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                _first(pack, const ['description', 'desc']),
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
                      if (_mounted.contains(_first(pack, const ['id', 'skill_package_id'])))
                        Tag(text: '已挂载', color: c.success),
                    ],
                  ),
                ),
          ],
        ],
      ],
    );
  }

  String _first(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = '${map[k] ?? ''}'.trim();
      if (v.isNotEmpty && v != 'null') return v;
    }
    return '';
  }
}

class _SkillRow extends StatelessWidget {
  const _SkillRow({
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
    final enabled = skill['enabled'] == true;
    final name = _first(const ['name', 'slug', 'id']);
    final kind = switch (_first(const ['kind'])) {
      'builtin' => '内置',
      'package' => '技能包',
      'workspace' => '工作区',
      final other => other.isEmpty ? '技能' : other,
    };
    final desc = _first(const ['description']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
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
                Text(
                  desc.isEmpty ? name : desc,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$name · $kind',
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
              ],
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
          const SizedBox(width: 8),
          PillButton(
            text: enabled ? '停用' : '启用',
            filled: !enabled,
            onTap: busy ? null : onToggle,
          ),
        ],
      ),
    );
  }

  String _first(List<String> keys) {
    for (final k in keys) {
      final v = '${skill[k] ?? ''}'.trim();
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
          border: Border.all(color: selected ? c.brand : c.borderInput),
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
