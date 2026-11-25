import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  Map<String, dynamic>? _policy;
  Map<String, dynamic>? _guard;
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
    final policy = await _hub.securityPolicy();
    final guard = await _hub.toolGuardRules();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _policy = policy.ok ? jsonObj(policy.body) : null;
      _guard = guard.ok ? jsonObj(guard.body) : null;
      if (!policy.ok && !guard.ok) _error = reasonOf(policy);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final policy = _policy;
    final guard = _guard;
    final rules = guard?['rules'];
    return SubPage(
      title: '安全防护',
      subtitle: '它被允许做什么',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '手机端只读；策略与拦截规则在网页端修改。',
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null) ...[
          if (policy != null) ...[
            SectionHeader(title: '全局策略'),
            const SizedBox(height: 8),
            for (final e in policy.entries)
              if (e.value is Map || e.value is List) ...[
                OctopCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.key,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (e.value is Map)
                        for (final x in (e.value as Map).entries)
                          KvRow(
                            label: '${x.key}',
                            value: _value(x.value),
                          ),
                      if (e.value is List)
                        Text(
                          (e.value as List).map((x) => '$x').join('、'),
                          style: TextStyle(
                            fontSize: 12,
                            color: c.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
          ],
          if (rules is List) ...[
            SectionHeader(
              title: '命令拦截规则',
              trailing: '${guard?['rule_count'] ?? rules.length} 条',
            ),
            const SizedBox(height: 8),
            if (guard?['path'] != null)
              HintCard(text: '${guard!['path']}'),
            for (final rule in rules.whereType<Map>())
              OctopCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in rule.entries)
                      KvRow(label: '${e.key}', value: _value(e.value)),
                  ],
                ),
              ),
          ],
        ],
      ],
    );
  }

  String _value(Object? value) {
    if (value == null) return '—';
    if (value is bool) return value ? '开启' : '关闭';
    if (value is List) return value.map((e) => '$e').join('、');
    return '$value';
  }
}
