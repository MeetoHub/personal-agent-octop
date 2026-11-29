import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

/// 安全防护（网页端「安全防护」）。
///
/// GET /api/admin/security                   全局安全策略（hitl / filesystem / pii / skill_scan / tool_guard）
/// GET /api/admin/security/tool-guard/rules  命令拦截规则清单（rules / path / rule_count）
///
/// 只读。任何一条策略关错都可能让 agent 越权或直接停摆，手机上不做编辑。
class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));

  Map<String, dynamic>? _policy;
  Map<String, dynamic>? _rules;
  bool _policyLoading = true;
  bool _rulesLoading = true;
  String? _policyError;
  String? _rulesError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _policyLoading = true;
      _rulesLoading = true;
      _policy = null;
      _rules = null;
      _policyError = null;
      _rulesError = null;
    });
    final results = await Future.wait([
      _hub.securityPolicy(),
      _hub.toolGuardRules(),
    ]);
    if (!mounted) return;
    final policy = results[0];
    final rules = results[1];
    setState(() {
      _policyLoading = false;
      _rulesLoading = false;
      _policy = null;
      _rules = null;
      if (!policy.ok) {
        _policyError = reasonOf(policy);
      } else {
        final obj = jsonObj(policy.body);
        if (obj == null) {
          _policyError = '返回的不是对象：${_take(policy.body, 80)}';
        } else {
          _policy = obj;
        }
      }
      if (!rules.ok) {
        _rulesError = reasonOf(rules);
      } else {
        final obj = jsonObj(rules.body);
        if (obj == null) {
          _rulesError = '返回的不是对象：${_take(rules.body, 80)}';
        } else {
          _rules = obj;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final policy = _policy;
    final rules = _rules;
    final ruleCount = rules != null ? _intVal(rules['rule_count']) : null;
    final enabledCount = [
      'hitl',
      'filesystem',
      'pii',
      'tool_guard',
    ].where((key) => _obj(policy?[key])?['enabled'] == true).length;

    return SubPage(
      title: '安全防护',
      subtitle: '它被允许做什么',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '这里只读。策略在网页端改——关掉任何一条都可能让 agent 越权或直接卡住。',
      children: [
        const _ReadonlyNotice(),
        if (_policyLoading)
          _LoadingCard(text: '正在读取安全策略…')
        else if (_policyError != null)
          _ErrorCard(reason: _policyError!, onRetry: _load)
        else if (policy != null) ...[
          _SummaryCard(enabledCount: enabledCount, ruleCount: ruleCount),
          const SizedBox(height: 10),
          _GroupCard(
            glyph: HubGlyph.security,
            title: '运行边界',
            description: '文件系统、隐私脱敏与技能扫描决定 agent 能读到什么、能看到什么。',
            tone: _Tone.warning,
            trailing: '3 项',
            children: [
              _filesystemCard(policy),
              const SizedBox(height: 10),
              _piiCard(policy),
              const SizedBox(height: 10),
              _skillScanCard(policy),
            ],
          ),
          const SizedBox(height: 10),
          _GroupCard(
            glyph: HubGlyph.user,
            title: '人工确认',
            description: 'HITL 让高风险工具在执行前停下来等真人点头。',
            tone: _Tone.warning,
            trailing: '1 项',
            children: [_hitlCard(policy)],
          ),
          const SizedBox(height: 10),
          _GroupCard(
            glyph: HubGlyph.security,
            title: '危险操作拦截',
            description: '命令拦截是最后一道闸；关掉它，危险命令会直接落到本地环境。',
            tone: _Tone.danger,
            trailing: '1 项',
            children: [_toolGuardCard(policy)],
          ),
        ],
        const SizedBox(height: 10),
        _GroupCard(
          glyph: HubGlyph.security,
          title: '拦截清单',
          description: '这些规则来自服务端规则文件；严重度越高，误放行代价越大。',
          tone: _Tone.danger,
          trailing: ruleCount != null ? '$ruleCount 条' : null,
          children: [
            if (_rulesLoading)
              const _LoadingRow(text: '正在读取拦截规则…')
            else if (_rulesError != null)
              _ErrorRow(reason: _rulesError!, onRetry: _load)
            else if (rules != null)
              _RulesBody(rules: rules),
          ],
        ),
      ],
    );
  }
}

String _take(String value, int max) =>
    value.length > max ? value.substring(0, max) : value;

Map<String, dynamic>? _obj(Object? value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

List<dynamic> _arr(Object? value) => value is List ? value : const [];

int _intVal(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

String _join(Object? value, String separator) {
  final list = _arr(value);
  return list.map((e) => '$e').join(separator);
}

// ────────────────────────── 只读提示 ──────────────────────────

class _ReadonlyNotice extends StatelessWidget {
  const _ReadonlyNotice();

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
            child: Center(
              child: HubIcon(HubGlyph.security, color: c.danger, size: 19),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '只读 · 改动请回网页端',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.danger,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '这里只是核对现状；关闭任意一道防线都可能让 agent 越权或直接卡住。',
                  style: TextStyle(
                    fontSize: 11,
                    height: 16 / 11,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────── 概览 ──────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.enabledCount, required this.ruleCount});

  final int enabledCount;
  final int? ruleCount;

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
                  child: HubIcon(HubGlyph.security, color: c.danger, size: 22),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '安全防线概览',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Tag(
                text: '已开启 $enabledCount/4',
                color: enabledCount >= 3 ? c.success : c.danger,
              ),
              const SizedBox(width: 8),
              Tag(
                text: '拦截 ${ruleCount ?? '…'} 条',
                color: ruleCount == null || ruleCount == 0
                    ? c.danger
                    : c.warningText,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ────────────────────────── 分组与策略 ──────────────────────────

enum _Tone { normal, warning, danger }

Color _toneColor(_Tone tone, OctopColors c) {
  switch (tone) {
    case _Tone.normal:
      return c.textSecondary;
    case _Tone.warning:
      return c.warningText;
    case _Tone.danger:
      return c.danger;
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.glyph,
    required this.title,
    required this.description,
    required this.tone,
    required this.children,
    this.trailing,
  });

  final HubGlyph glyph;
  final String title;
  final String description;
  final _Tone tone;
  final String? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final accent = _toneColor(tone, c);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: tone == _Tone.danger
            ? c.danger.withValues(alpha: 0.06)
            : c.surface,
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
                child: Center(child: HubIcon(glyph, color: accent, size: 18)),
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
                        color: accent,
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

class _PolicyCard extends StatelessWidget {
  const _PolicyCard({
    required this.title,
    required this.node,
    required this.glyph,
    required this.tone,
    required this.children,
  });

  final String title;
  final Map<String, dynamic>? node;
  final HubGlyph glyph;
  final _Tone tone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final on = node?['enabled'] == true;
    final accent = _toneColor(tone, c);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: c.bgSecondary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HubIcon(glyph, color: accent, size: 17),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Tag(text: on ? '开启' : '关闭', color: on ? c.success : c.danger),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

Widget _filesystemCard(Map<String, dynamic> o) {
  final fs = _obj(o['filesystem']);
  final ruleList = _arr(fs?['rules']);
  final first = ruleList.isNotEmpty ? _obj(ruleList.first) : null;
  final operations = first?['operations'];
  final paths = first?['paths'];
  return _PolicyCard(
    title: '文件系统管控',
    node: fs,
    glyph: HubGlyph.storage,
    tone: _Tone.warning,
    children: [
      KvRow(label: '状态', value: fs?['enabled'] == true ? '开启' : '关闭'),
      KvRow(label: '规则数', value: '${ruleList.length}'),
      if (ruleList.isNotEmpty) ...[
        KvRow(label: '模式', value: '${first?['mode'] ?? ''}'),
        KvRow(
          label: '操作',
          value: operations == null ? '—' : _join(operations, '/'),
        ),
        if (paths != null) KvRow(label: '保护路径', value: _join(paths, '\n')),
      ],
    ],
  );
}

Widget _piiCard(Map<String, dynamic> o) {
  final pii = _obj(o['pii']);
  final surfaces = pii?['surfaces'];
  return _PolicyCard(
    title: '隐私脱敏 PII',
    node: pii,
    glyph: HubGlyph.user,
    tone: _Tone.warning,
    children: [
      KvRow(label: '状态', value: pii?['enabled'] == true ? '开启' : '关闭'),
      KvRow(label: '策略', value: '${pii?['strategy'] ?? ''}'),
      KvRow(
        label: '作用面',
        value: surfaces == null ? '—' : _join(surfaces, ' / '),
      ),
    ],
  );
}

Widget _skillScanCard(Map<String, dynamic> o) {
  final scan = _obj(o['skill_scan']);
  return _PolicyCard(
    title: '技能扫描',
    node: scan,
    glyph: HubGlyph.skill,
    tone: _Tone.normal,
    children: [KvRow(label: '模式', value: '${scan?['mode'] ?? ''}')],
  );
}

Widget _hitlCard(Map<String, dynamic> o) {
  final hitl = _obj(o['hitl']);
  final decisions = hitl?['allowed_decisions'];
  return _PolicyCard(
    title: '工具人工确认 HITL',
    node: hitl,
    glyph: HubGlyph.user,
    tone: _Tone.warning,
    children: [
      KvRow(label: '状态', value: hitl?['enabled'] == true ? '开启' : '关闭'),
      KvRow(label: '适用工具', value: '${hitl?['tools'] ?? ''}'),
      KvRow(
        label: '允许决策',
        value: decisions == null ? '—' : _join(decisions, ' / '),
      ),
    ],
  );
}

Widget _toolGuardCard(Map<String, dynamic> o) {
  final guard = _obj(o['tool_guard']);
  return _PolicyCard(
    title: '命令拦截 Tool Guard',
    node: guard,
    glyph: HubGlyph.security,
    tone: _Tone.danger,
    children: [
      KvRow(label: '状态', value: guard?['enabled'] == true ? '开启' : '关闭'),
      KvRow(label: '模式', value: '${guard?['mode'] ?? ''}'),
    ],
  );
}

// ────────────────────────── 拦截清单 ──────────────────────────

class _RulesBody extends StatelessWidget {
  const _RulesBody({required this.rules});

  final Map<String, dynamic> rules;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final arr = _arr(rules['rules']);
    final count = rules['rule_count'] != null
        ? _intVal(rules['rule_count'])
        : arr.length;
    final path = '${rules['path'] ?? ''}'.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.bgSecondary,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '规则文件',
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      path.isEmpty ? '—' : path,
                      style: TextStyle(fontSize: 11, color: c.textPrimary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tag(
                text: '$count 条',
                color: count == 0 ? c.danger : c.warningText,
              ),
            ],
          ),
        ),
        if (arr.isEmpty) ...[
          const SizedBox(height: 12),
          const _EmptyRow(text: '没有生效的拦截规则'),
        ] else
          for (final raw in arr)
            if (raw is Map) ...[
              const SizedBox(height: 10),
              _RuleCard(rule: Map<String, dynamic>.from(raw)),
            ],
      ],
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({required this.rule});

  final Map<String, dynamic> rule;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final severity = '${rule['severity'] ?? ''}'.trim();
    final Color color;
    switch (severity) {
      case 'HIGH':
      case 'CRITICAL':
        color = c.danger;
      case 'MEDIUM':
        color = c.warningText;
      case 'LOW':
        color = c.textTertiary;
      default:
        color = c.brand;
    }
    final tools = rule['tools'];
    final remediation = '${rule['remediation'] ?? ''}'.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: c.bgSecondary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${rule['id'] ?? ''}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tag(text: severity.isEmpty ? '?' : severity, color: color),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '${rule['description'] ?? ''}',
            style: TextStyle(
              fontSize: 11,
              height: 16 / 11,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '工具 ${_join(tools, '/')}',
            style: TextStyle(fontSize: 10, color: c.textTertiary),
          ),
          if (remediation.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              remediation,
              style: TextStyle(
                fontSize: 10,
                height: 15 / 10,
                color: c.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ────────────────────────── 状态行 ──────────────────────────

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
      ),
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

class _LoadingRow extends StatelessWidget {
  const _LoadingRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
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

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.reason, required this.onRetry});

  final String reason;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '读取失败：$reason',
            style: TextStyle(fontSize: 12, height: 17 / 12, color: c.danger),
          ),
          const SizedBox(height: 10),
          PillButton(text: '重试', filled: false, onTap: onRetry),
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
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
            child: Center(
              child: HubIcon(
                HubGlyph.security,
                color: c.textTertiary,
                size: 18,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 12, color: c.textTertiary)),
        ],
      ),
    );
  }
}
