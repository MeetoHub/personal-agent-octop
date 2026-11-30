import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/hub_icons.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const _common = [
    _Entry('定时', '按计划自动做的事', HubGlyph.clock, '/schedule'),
    _Entry('Token 统计', '它花了多少', HubGlyph.usage, '/settings/usage'),
  ];

  static const _settings = [
    _Entry('通道', '从哪里找它说话', HubGlyph.channel, '/settings/channels'),
    _Entry('连接器', '外部服务接入', HubGlyph.connector, '/settings/connectors'),
    _Entry('技能包', '它会的本事', HubGlyph.skill, '/settings/skills'),
    _Entry('领域模板', '从模板招领域 worker', HubGlyph.skill,
        '/settings/worker-templates'),
    _Entry('团队', '根与领域 worker 的分工', HubGlyph.user, '/experts'),
    _Entry('云端协同', '腾讯云主机概况', HubGlyph.cloud, '/settings/cloud'),
  ];

  static const _admin = [
    _Entry('用户管理', '谁能用这个本体', HubGlyph.user, '/settings/users'),
    _Entry('模型配置', '它用哪个脑子', HubGlyph.model, '/settings/models'),
    _Entry('存储管理', '文件存在哪', HubGlyph.storage, '/settings/storage'),
    _Entry('插件管理', '给本体装的本事', HubGlyph.plugin, '/settings/plugins'),
    _Entry('安全防护', '它被允许做什么', HubGlyph.security, '/settings/security'),
    _Entry('应用设置', '本体启动配置', HubGlyph.app, '/settings/app'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.octop;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 26),
        children: [
          Row(
            children: [
              Pressable(
                onTap: () => Navigator.of(context).maybePop(),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: Text(
                      '‹',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w300,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const PageHeader(title: '设置'),
          const SizedBox(height: 12),
          SectionHeader(title: '常用', trailing: '${_common.length} 项'),
          const SizedBox(height: 8),
          _EntryGroup(entries: _common),
          const SizedBox(height: 12),
          SectionHeader(title: '设置', trailing: '${_settings.length} 项'),
          const SizedBox(height: 8),
          _EntryGroup(entries: _settings),
          const SizedBox(height: 12),
          SectionHeader(
            title: '管理',
            trailing: '管理员可见 · ${_admin.length} 项',
          ),
          const SizedBox(height: 8),
          _EntryGroup(entries: _admin),
          const SizedBox(height: 12),
          const SectionHeader(title: '本机能力', trailing: '这台手机上独有，网页端没有'),
          const SizedBox(height: 8),
          OctopCard(
            onTap: () => context.push('/settings/phone'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: _LocalRow(
              glyph: HubGlyph.device,
              color: c.brand,
              title: '手机能力',
              subtitle: '数据读取 / 无障碍前台 / 虚拟屏后台',
            ),
          ),
          const SizedBox(height: 12),
          OctopCard(
            onTap: () => context.push('/settings/health'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: _LocalRow(
              glyph: HubGlyph.clock,
              color: c.success,
              title: '健康数据获取',
              subtitle: '用机情况 / 步数 / 睡眠 / 心率 / 手表',
            ),
          ),
          const SizedBox(height: 12),
          Pressable(
            scaleDown: 0.985,
            onTap: () => ref.read(sessionProvider.notifier).logout(),
            child: Glass(
              borderRadius: BorderRadius.circular(22),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  children: [
                    Text(
                      '退出登录',
                      style: TextStyle(fontSize: 15, color: c.danger),
                    ),
                    const Spacer(),
                    Text(
                      '›',
                      style: TextStyle(fontSize: 16, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Octop 手机端 · Flutter 客户端\n推理、记忆、工具全在 NAS 本体执行，客户端不落地任何状态。',
            style: TextStyle(
              fontSize: 11,
              height: 17 / 11,
              color: c.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Entry {
  const _Entry(this.title, this.subtitle, this.glyph, this.route);

  final String title;
  final String subtitle;
  final HubGlyph glyph;
  final String route;
}

class _EntryGroup extends StatelessWidget {
  const _EntryGroup({required this.entries});

  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Glass(
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 52, right: 16),
                  child: Container(height: 1, color: c.borderPrimary),
                ),
              _EntryRow(entry: entries[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      scaleDown: 0.99,
      onTap: () => context.push(entry.route),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.brand.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Center(
                child: HubIcon(entry.glyph, color: c.brand, size: 18),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.subtitle,
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '›',
              style: TextStyle(fontSize: 18, color: c.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalRow extends StatelessWidget {
  const _LocalRow({
    required this.glyph,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final HubGlyph glyph;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Row(
      children: [
        HubIcon(glyph, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontSize: 14, color: c.textPrimary),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ],
          ),
        ),
        Text('›', style: TextStyle(fontSize: 18, color: c.textTertiary)),
      ],
    );
  }
}
