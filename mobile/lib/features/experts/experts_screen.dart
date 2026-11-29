import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/model/models.dart';
import '../../core/sync/sync_repository.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expert_avatar.dart';
import '../../widgets/glass.dart';

class ExpertsScreen extends ConsumerWidget {
  const ExpertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.octop;
    final workspace = ref.watch(workspaceProvider);
    final roots = workspace.experts.where((e) => e.isRootAgent).toList()
      ..sort((a, b) => (a.isArchived ? 1 : 0).compareTo(b.isArchived ? 1 : 0));
    final workers = workspace.experts.where((e) => !e.isRootAgent).toList()
      ..sort((a, b) => (a.isArchived ? 1 : 0).compareTo(b.isArchived ? 1 : 0));

    final subtitle = workspace.experts.isEmpty
        ? '只有根能对话，worker 按领域分工'
        : workers.isEmpty
            ? '根智能体 · 还没有领域 worker'
            : '根 ${roots.length} 位 · 领域 worker ${workers.length} 位';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 26),
        children: [
          Row(
            children: [
              Pressable(
                onTap: () => Navigator.of(context).maybePop(),
                child: Glass(
                  borderRadius: BorderRadius.circular(20),
                  elevated: false,
                  width: 40,
                  height: 40,
                  child: const Center(
                    child: Icon(Icons.chevron_left, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PageHeader(
                  title: '团队',
                  subtitle: subtitle,
                  trailing: PillButton(
                    text: '刷新',
                    filled: false,
                    onTap: () => ref.read(workspaceProvider.notifier).refresh(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (workspace.experts.isEmpty)
            const EmptyHint(text: '没取到团队成员。点右上角刷新试试。')
          else ...[
            if (roots.isNotEmpty) ...[
              const SectionHeader(title: '根智能体', trailing: '唯一能对话的 agent'),
              const SizedBox(height: 8),
              for (final e in roots)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ExpertCard(
                    expert: e,
                    onTap: () => context.push('/expert/${e.id}'),
                  ),
                ),
            ],
            if (workers.isNotEmpty) ...[
              const SectionHeader(title: '领域团队', trailing: '只读 · 由根调度'),
              const SizedBox(height: 8),
              for (final e in workers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ExpertCard(
                    expert: e,
                    onTap: () => context.push('/expert/${e.id}'),
                  ),
                ),
            ],
          ],
          if (workspace.refreshing)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: Text(
                  '刷新中…',
                  style: TextStyle(fontSize: 12, color: c.textTertiary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExpertCard extends StatelessWidget {
  const _ExpertCard({required this.expert, required this.onTap});

  final Expert expert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final tint = Color(expert.color);
    final root = expert.isRootAgent;
    return Pressable(
      scaleDown: 0.985,
      onTap: onTap,
      child: Glass(
        borderRadius: BorderRadius.circular(20),
        tint: tint,
        child: Column(
          children: [
            Container(
              height: 2,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ExpertAvatar(
                        iconUrl: expert.iconUrl,
                        iconName: expert.iconName,
                        accent: tint,
                        slot: 42,
                        imageLoader: (url) => SyncRepository().imageBytes(url),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              expert.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              expert.role.trim().isEmpty
                                  ? (root ? '根智能体' : '领域专家')
                                  : expert.role,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textTertiary,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (expert.online ? c.success : c.textTertiary)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  StatusDot(
                                    color: expert.online
                                        ? c.success
                                        : c.textTertiary,
                                    size: 6,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    expert.online ? '在线' : '离线',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: expert.online
                                          ? c.success
                                          : c.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Tag(
                        text: root ? '根智能体' : '领域团队',
                        color: root ? c.brand : c.textTertiary,
                      ),
                      if (domainLabel(expert.domain) != null)
                        Tag(
                          text: domainLabel(expert.domain)!,
                          color: _domainColor(c, expert.domain),
                        ),
                      if (expert.isArchived)
                        Tag(text: '已归档', color: c.textTertiary),
                    ],
                  ),
                  if (expert.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      expert.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 19 / 12,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                  if (expert.enabledTools.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in expert.enabledTools.take(3))
                          Tag(text: t, color: tint),
                        if (expert.enabledTools.length > 3)
                          Text(
                            '+${expert.enabledTools.length - 3}',
                            style: TextStyle(
                              fontSize: 10,
                              color: c.textTertiary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _domainColor(OctopColors c, String? domain) {
    return switch ((domain ?? '').trim().toLowerCase()) {
      'health' => c.success,
      'finance' => c.warningText,
      'research' => const Color(0xFF8B7BFF),
      'project' => const Color(0xFF4C8DFF),
      _ => c.textTertiary,
    };
  }
}
