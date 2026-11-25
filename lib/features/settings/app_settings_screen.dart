import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import 'settings_common.dart';

class AppSettingsScreen extends ConsumerStatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  ConsumerState<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends ConsumerState<AppSettingsScreen> {
  late final HubApi _api = HubApi(ref.read(octopClientProvider));
  Map<String, dynamic>? _data;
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
    final res = await _api.appConfig();
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _loading = false;
        _error = reasonOf(res);
      });
      return;
    }
    final value = jsonDecodeMap(res.body);
    setState(() {
      _loading = false;
      _data = value;
      if (value == null) _error = '返回的不是对象：${res.body}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final c = context.octop;
    final data = _data;
    final config = data?['config'] is Map
        ? Map<String, dynamic>.from(data!['config'] as Map)
        : null;
    final valid = data?['valid'] == true;
    return SubPage(
      title: '应用设置',
      subtitle: '外观偏好与本体启动配置',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '下方本体配置为只读展示。这些是进程启动参数，改完要重启本体才生效，所以不在手机端提供编辑。',
      children: [
        const SectionTitle(text: '外观'),
        KvCard(
          children: [
            Pressable(
              onTap: () => _pickMode(theme),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '主题模式',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '跟随系统 / 浅色 / 深色',
                            style: TextStyle(
                              fontSize: 11,
                              color: c.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      theme.mode.labelZh,
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Pressable(
              onTap: () => _pickPalette(theme),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '品牌配色',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '选一个你喜欢的颜色',
                            style: TextStyle(
                              fontSize: 11,
                              color: c.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: octopColors(theme.palette, false).brand,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.borderPrimary),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      theme.palette.labelZh,
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_loading) const LoadingBlock(),
        if (_error != null) ErrorBlock(reason: _error!, onRetry: _load),
        if (data != null) ...[
          KvCard(
            children: [
              Row(
                children: [
                  Text(
                    '配置文件',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: c.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Tag(
                    text: valid ? '格式正确' : '格式错误',
                    color: valid ? c.success : c.danger,
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                '${data['path'] ?? ''}',
                style: TextStyle(
                  fontSize: 10,
                  height: 15 / 10,
                  color: c.textTertiary,
                ),
              ),
              if ('${data['error'] ?? ''}'.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '${data['error']}',
                  style: TextStyle(fontSize: 11, color: c.danger),
                ),
              ],
            ],
          ),
          if (config == null)
            const EmptyHint(
              text: '服务端没解析出配置结构，可能是文件被手工改坏了。原始内容在网页端可见。',
            )
          else ...[
            const SectionTitle(text: '网络'),
            KvCard(children: _rows(config, const [
              'bind_host',
              'port',
              'enable_dashboard',
              'enable_api_docs',
            ], c)),
            const SectionTitle(text: '登录与令牌'),
            KvCard(children: _rows(config, const [
              'access_token_ttl_seconds',
              'login_max_attempts',
              'session_ttl_seconds',
              'require_auth',
            ], c)),
            const SectionTitle(text: '运行'),
            KvCard(children: _rows(config, const [
              'data_dir',
              'workspace_dir',
              'log_level',
              'timezone',
              'language',
            ], c)),
            const SectionTitle(text: '其他'),
            KvCard(children: _rows(config, const [], c, exclude: const {
              'bind_host',
              'port',
              'enable_dashboard',
              'enable_api_docs',
              'access_token_ttl_seconds',
              'login_max_attempts',
              'session_ttl_seconds',
              'require_auth',
              'data_dir',
              'workspace_dir',
              'log_level',
              'timezone',
              'language',
            })),
          ],
        ],
      ],
    );
  }

  List<Widget> _rows(
    Map<String, dynamic> config,
    List<String> keys,
    OctopColors c, {
    Set<String>? exclude,
  }) {
    final entries = keys.isNotEmpty
        ? [for (final k in keys) if (config.containsKey(k)) MapEntry(k, config[k])]
        : [
            for (final e in config.entries)
              if (!(exclude?.contains(e.key) ?? false)) e,
          ];
    if (entries.isEmpty) {
      return [
        Text(
          '—',
          style: TextStyle(fontSize: 12, color: c.textTertiary),
        ),
      ];
    }
    return [
      for (final e in entries)
        KvRow(label: _label(e.key), value: _value(e.value)),
    ];
  }

  String _label(String key) {
    return switch (key) {
      'bind_host' => '监听地址',
      'port' => '端口',
      'enable_dashboard' => '仪表盘',
      'enable_api_docs' => 'API 文档',
      'access_token_ttl_seconds' => '令牌有效期',
      'login_max_attempts' => '登录失败上限',
      'session_ttl_seconds' => '会话有效期',
      'require_auth' => '强制登录',
      'data_dir' => '数据目录',
      'workspace_dir' => '工作区目录',
      'log_level' => '日志级别',
      'timezone' => '时区',
      'language' => '语言',
      _ => key,
    };
  }

  String _value(Object? value) {
    if (value == null) return '—';
    if (value is bool) return value ? '开启' : '关闭';
    if (value is num) {
      if (value is int && value > 3600 && value % 3600 == 0) {
        return '${value ~/ 3600} 小时';
      }
      return '$value';
    }
    if (value is String) return value;
    if (value is List) return value.join('、');
    if (value is Map) return jsonEncode(value);
    return '$value';
  }

  Future<void> _pickMode(ThemeController theme) async {
    final c = context.octop;
    final next = await showDialog<OctopThemeMode>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: c.bgElevated,
        title: Text('主题模式', style: TextStyle(color: c.textPrimary)),
        children: [
          for (final mode in OctopThemeMode.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, mode),
              child: Row(
                children: [
                  Icon(
                    theme.mode == mode
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 18,
                    color: theme.mode == mode ? c.brand : c.textTertiary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    mode.labelZh,
                    style: TextStyle(color: c.textPrimary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (next != null) await theme.setMode(next);
  }

  Future<void> _pickPalette(ThemeController theme) async {
    final c = context.octop;
    final next = await showDialog<OctopPalette>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: c.bgElevated,
        title: Text('品牌配色', style: TextStyle(color: c.textPrimary)),
        children: [
          for (final palette in OctopPalette.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, palette),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: octopColors(palette, false).brand,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    palette.labelZh,
                    style: TextStyle(color: c.textPrimary),
                  ),
                  const Spacer(),
                  if (theme.palette == palette)
                    Icon(Icons.check, size: 16, color: c.brand),
                ],
              ),
            ),
        ],
      ),
    );
    if (next != null) await theme.setPalette(next);
  }
}

Map<String, dynamic>? jsonDecodeMap(String body) {
  try {
    final value = jsonDecode(body);
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  } catch (_) {
    return null;
  }
}
