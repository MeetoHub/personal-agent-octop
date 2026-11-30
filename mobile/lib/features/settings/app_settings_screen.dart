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
    final db = config?['database'] is Map
        ? Map<String, dynamic>.from(config!['database'] as Map)
        : null;
    final tls = config?['tls'] is Map
        ? Map<String, dynamic>.from(config!['tls'] as Map)
        : null;
    final overrides = data?['overrides'] is List
        ? (data!['overrides'] as List)
              .map((e) => '$e')
              .where((e) => e.trim().isNotEmpty)
              .toList(growable: false)
        : const <String>[];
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
            const EmptyHint(text: '服务端没解析出配置结构，可能是文件被手工改坏了。原始内容在网页端可见。')
          else ...[
            const SectionTitle(text: '网络'),
            KvCard(
              children: [
                KvRow(label: '监听地址', value: '${config['bind_host'] ?? ''}'),
                KvRow(label: '端口', value: '${_intOf(config['port'])}'),
                KvRow(
                  label: '仪表盘',
                  value: config['enable_dashboard'] == true ? '开启' : '关闭',
                ),
                KvRow(
                  label: 'API 文档',
                  value: config['enable_api_docs'] == true ? '开启' : '关闭',
                ),
              ],
            ),
            const SectionTitle(text: '登录与令牌'),
            KvCard(
              children: [
                KvRow(
                  label: '令牌有效期',
                  value: _ttlOf(config['access_token_ttl_seconds']),
                ),
                KvRow(
                  label: '登录失败上限',
                  value: '${_intOf(config['login_max_attempts'])} 次',
                ),
                KvRow(
                  label: '锁定时长',
                  value: '${_intOf(config['login_lockout_seconds']) ~/ 60} 分钟',
                ),
                KvRow(
                  label: '需安装口令',
                  value: config['require_setup_password'] == true ? '是' : '否',
                ),
                KvRow(
                  label: '时区',
                  value: '${config['default_timezone'] ?? ''}',
                ),
              ],
            ),
            const SectionTitle(text: '存储与日志'),
            KvCard(
              children: [
                KvRow(label: '数据库', value: _strOf(db, 'driver')),
                KvRow(label: '数据文件', value: _strOf(db, 'sqlite_path')),
                KvRow(label: '日志级别', value: '${config['log_level'] ?? ''}'),
                KvRow(
                  label: '上传上限',
                  value: '${_intOf(config['max_upload_mb'])} MB',
                ),
              ],
            ),
            const SectionTitle(text: '证书'),
            KvCard(
              children: [
                KvRow(
                  label: 'TLS',
                  value: tls?['enabled'] == true ? '开启' : '关闭',
                ),
                KvRow(label: '模式', value: _strOf(tls, 'mode')),
                KvRow(label: '域名', value: _domainsOf(tls)),
              ],
            ),
            if (overrides.isNotEmpty) ...[
              const SectionTitle(text: '环境变量覆盖'),
              KvCard(
                children: [
                  Text(
                    '以下环境变量会覆盖配置文件里的同名项：',
                    style: TextStyle(fontSize: 11, color: c.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  for (final item in overrides)
                    Text(
                      item,
                      style: TextStyle(fontSize: 11, color: c.textPrimary),
                    ),
                ],
              ),
            ],
            if (data['restart_available'] == true)
              const HintCard(text: '这个部署支持重启本体。改完配置后请在网页端重启，手机端不发重启请求。'),
          ],
        ],
      ],
    );
  }

  int _intOf(Object? value) => value is num ? value.toInt() : 0;

  String _ttlOf(Object? value) {
    final seconds = _intOf(value);
    return seconds > 0 ? '${seconds ~/ 3600} 小时' : '—';
  }

  String _strOf(Map<String, dynamic>? section, String key) {
    if (section == null) return '';
    return '${section[key] ?? ''}';
  }

  String _domainsOf(Map<String, dynamic>? tls) {
    final domains = tls?['domains'];
    if (domains is! List) return '';
    return domains
        .map((e) => '$e')
        .where((e) => e.trim().isNotEmpty)
        .join(', ');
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
                  Text(mode.labelZh, style: TextStyle(color: c.textPrimary)),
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
                  Text(palette.labelZh, style: TextStyle(color: c.textPrimary)),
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
