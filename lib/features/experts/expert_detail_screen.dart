import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/model/api_parse.dart';
import '../../core/model/models.dart';
import '../../core/sync/sync_repository.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expert_avatar.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';
import '../settings/settings_common.dart';

class ExpertDetailScreen extends ConsumerStatefulWidget {
  const ExpertDetailScreen({super.key, required this.agentId});

  final String agentId;

  @override
  ConsumerState<ExpertDetailScreen> createState() =>
      _ExpertDetailScreenState();
}

class _ExpertDetailScreenState extends ConsumerState<ExpertDetailScreen> {
  final SyncRepository _repo = SyncRepository();
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  ExpertDetail? _detail;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool? _archivedOverride;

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
    final base = ApiParse.expertDetail(await _repo.agentJson(widget.agentId));
    if (base == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '详情没取到：/api/agents/${widget.agentId} 没有返回 200。';
      });
      return;
    }
    final runtime =
        ApiParse.agentRuntime(await _repo.agentStatusJson(widget.agentId));
    final memory =
        ApiParse.memoryStat(await _repo.memoryStatsJson(widget.agentId));
    final tools =
        ApiParse.enabledTools(await _repo.toolSettingsJson(widget.agentId));
    final memoryDoc =
        ApiParse.docContent(await _repo.strongMemoryJson(widget.agentId));
    final userDoc =
        ApiParse.docContent(await _repo.userProfileJson(widget.agentId));
    if (!mounted) return;
    setState(() {
      _detail = ExpertDetail(
        id: base.id,
        name: base.name,
        description: base.description,
        persona: base.persona,
        model: base.model,
        state: runtime.state.isEmpty ? base.state : runtime.state,
        visibility: base.visibility,
        welcome: base.welcome,
        iconUrl: base.iconUrl,
        knowledgeBaseIds: base.knowledgeBaseIds,
        skillPackageIds: base.skillPackageIds,
        mcpServers: base.mcpServers,
        memory: memory,
        channels: runtime.channels,
        cronJobs: runtime.cronJobs,
        tools: tools,
        memoryDoc: memoryDoc,
        userDoc: userDoc,
      );
      _loading = false;
    });
  }

  Expert? get _expert {
    for (final e in ref.watch(workspaceProvider).experts) {
      if (e.id == widget.agentId) return e;
    }
    return null;
  }

  bool get _isRoot =>
      _expert?.isRootAgent ??
      (widget.agentId == ref.read(workspaceProvider).activeAgentId);

  bool get _archived => _archivedOverride ?? (_expert?.isArchived == true);

  String? _parentName(Expert? expert) {
    final id = expert?.parentAgentId;
    if (id == null || id.isEmpty) return null;
    for (final e in ref.read(workspaceProvider).experts) {
      if (e.id == id) return e.name;
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final d = _detail;
    final expert = _expert;
    final library = ref.watch(workspaceProvider).library;
    final parentName = _parentName(expert);
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 16, 0),
            child: Row(
              children: [
                Pressable(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: OctopIcon(
                        'chevron-left',
                        size: 22,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ),
                Text(
                  _isRoot ? '根智能体' : '领域成员',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const Spacer(),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                if (_isRoot) ...[
                  _HeaderAction(
                    icon: 'pencil',
                    label: '改名',
                    onTap: _rename,
                  ),
                  _HeaderAction(
                    icon: 'image',
                    label: '换头像',
                    onTap: _pickAvatar,
                  ),
                ],
                if (!_isRoot)
                  _HeaderAction(
                    icon: 'refresh-cw',
                    label: _archived ? '恢复' : '归档',
                    onTap: _toggleArchive,
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: LoadingBlock())
                : _error != null
                    ? ListView(
                        padding: const EdgeInsets.all(18),
                        children: [
                          ErrorBlock(reason: _error!, onRetry: _load),
                        ],
                      )
                    : d == null
                        ? const SizedBox.shrink()
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
                            children: [
                              _HeadCard(
                                detail: d,
                                expert: expert,
                                archived: _archived,
                                isRoot: _isRoot,
                                parentName: parentName,
                                onResetAvatar: _resetAvatar,
                              ),
                              const SizedBox(height: 12),
                              _MemoryCard(memory: d.memory),
                              const SizedBox(height: 12),
                              _DocCard(
                                title: '强记忆 · MEMORY.md',
                                hint: '还没有 MEMORY.md。',
                                content: d.memoryDoc,
                              ),
                              const SizedBox(height: 12),
                              _DocCard(
                                title: '用户画像 · USER.md',
                                hint: '还没有 USER.md。',
                                content: d.userDoc,
                              ),
                              const SizedBox(height: 12),
                              _CapabilityCard(
                                detail: d,
                                library: library,
                              ),
                              const SizedBox(height: 12),
                              _ChannelCard(detail: d),
                              if (d.welcome.trim().isNotEmpty) ...[
                                const SizedBox(height: 12),
                                _IntroCard(text: d.welcome),
                              ],
                            ],
                          ),
          ),
        ],
      ),
    );
  }

  Future<void> _rename() async {
    final c = context.octop;
    final controller = TextEditingController(text: _detail?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgElevated,
        title: Text('修改名字', style: TextStyle(color: c.textPrimary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: c.textPrimary),
          decoration: const InputDecoration(hintText: '新名字'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    setState(() => _busy = true);
    final res = await _api.patchAgent(widget.agentId, {'name': name});
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok) {
      await _load();
      await ref.read(workspaceProvider.notifier).refresh();
    }
  }

  Future<void> _pickAvatar() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final file = files.first;
    final bytes = await file.readAsBytes();
    final ext = file.name.split('.').last.toLowerCase();
    final mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };
    setState(() => _busy = true);
    final ok = await _repo.uploadAvatar(widget.agentId, bytes, mime);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ExpertAvatar.clearCache();
      await _load();
      await ref.read(workspaceProvider.notifier).refresh();
    }
  }

  Future<void> _resetAvatar() async {
    setState(() => _busy = true);
    final ok = await _repo.deleteAvatar(widget.agentId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ExpertAvatar.clearCache();
      await _load();
      await ref.read(workspaceProvider.notifier).refresh();
    }
  }

  Future<void> _toggleArchive() async {
    final archive = !_archived;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        final c = context.octop;
        return AlertDialog(
          backgroundColor: c.bgElevated,
          title: Text(
            archive ? '归档这个领域成员？' : '恢复这个领域成员？',
            style: TextStyle(color: c.textPrimary),
          ),
          content: Text(
            archive
                ? '归档后它不再参与调度，定时任务会暂停。'
                : '恢复后重新参与调度，归档时暂停的定时任务会恢复。',
            style: TextStyle(color: c.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(archive ? '归档' : '恢复'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final res = archive
        ? await _api.archiveAgent(widget.agentId)
        : await _api.restoreAgent(widget.agentId);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res.ok) _archivedOverride = archive;
    });
    if (res.ok) {
      await ref.read(workspaceProvider.notifier).refresh();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('操作没成功，请稍后再试')),
      );
    }
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OctopIcon(icon, size: 18, color: c.textSecondary),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 9, color: c.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeadCard extends StatelessWidget {
  const _HeadCard({
    required this.detail,
    required this.expert,
    required this.archived,
    required this.isRoot,
    required this.parentName,
    required this.onResetAvatar,
  });

  final ExpertDetail detail;
  final Expert? expert;
  final bool archived;
  final bool isRoot;
  final String? parentName;
  final VoidCallback onResetAvatar;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final tint = expert == null ? c.brand : Color(expert!.color);
    final running = detail.state == 'running';
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExpertAvatar(
                iconUrl: detail.iconUrl.isEmpty ? expert?.iconUrl : detail.iconUrl,
                iconName: expert?.iconName,
                accent: tint,
                slot: 58,
                imageLoader: (url) => SyncRepository().imageBytes(url),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.name,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        StatusDot(
                          color: running ? c.success : c.textTertiary,
                          size: 7,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          running
                              ? '运行中'
                              : (detail.state.trim().isEmpty
                                  ? '未知状态'
                                  : detail.state),
                          style: TextStyle(
                            fontSize: 11,
                            color: running ? c.success : c.textTertiary,
                          ),
                        ),
                        if (detail.visibility.trim().isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(
                            detail.visibility,
                            style: TextStyle(
                              fontSize: 11,
                              color: c.textTertiary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (isRoot)
                Pressable(
                  onTap: onResetAvatar,
                  child: Text(
                    '恢复默认',
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
                ),
            ],
          ),
          if (detail.description.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              detail.description,
              style: TextStyle(
                fontSize: 13,
                height: 20 / 13,
                color: c.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Tag(
                text: isRoot ? '根智能体' : '领域团队',
                color: isRoot ? c.brand : c.textTertiary,
              ),
              if (domainLabel(expert?.domain) != null)
                Tag(
                  text: domainLabel(expert?.domain)!,
                  color: c.textTertiary,
                ),
              if (archived) Tag(text: '已归档', color: c.textTertiary),
              if (detail.persona.trim().isNotEmpty)
                Tag(text: '人格 ${detail.persona}', color: c.brand),
              Tag(text: '${detail.tools.length} 个工具', color: c.textTertiary),
            ],
          ),
          if (!isRoot && parentName != null) ...[
            const SizedBox(height: 8),
            Text(
              '上级 · $parentName',
              style: TextStyle(fontSize: 11, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.memory});

  final MemoryStat memory;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '记忆账本',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const Spacer(),
              Text(
                '共 ${memory.total}',
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _StatCell('原始事件', memory.rawEvents)),
              const SizedBox(width: 8),
              Expanded(child: _StatCell('记忆原子', memory.atoms)),
              const SizedBox(width: 8),
              Expanded(child: _StatCell('实体', memory.entities)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _StatCell('事件片段', memory.episodes)),
              const SizedBox(width: 8),
              Expanded(child: _StatCell('待确认', memory.pending)),
              const SizedBox(width: 8),
              Expanded(child: _StatCell('近 7 天', memory.atomsDelta7d)),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell(this.label, this.value);

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 9, color: c.textTertiary),
          ),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CapabilityCard extends StatelessWidget {
  const _CapabilityCard({required this.detail, required this.library});

  final ExpertDetail detail;
  final List<LibraryItem> library;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final kbNames = [
      for (final id in detail.knowledgeBaseIds)
        library
            .where((e) => e.id == id)
            .map((e) => e.title)
            .firstOrNull ??
            id,
    ];
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '能力',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _CapLine(
            label: '知识库',
            value: kbNames.isEmpty ? '未挂载' : '${kbNames.length} 个',
          ),
          if (kbNames.isNotEmpty) ...[
            const SizedBox(height: 8),
            _TagRow(items: kbNames, color: c.brand),
          ],
          const SizedBox(height: 14),
          _CapLine(
            label: '技能包',
            value: detail.skillPackageIds.isEmpty
                ? '未挂载'
                : '${detail.skillPackageIds.length} 个',
          ),
          if (detail.skillPackageIds.isNotEmpty) ...[
            const SizedBox(height: 8),
            _TagRow(items: detail.skillPackageIds, color: c.textTertiary),
          ],
          const SizedBox(height: 14),
          _CapLine(
            label: 'MCP 服务',
            value: detail.mcpServers.isEmpty
                ? '未配置'
                : '${detail.mcpServers.length} 个',
          ),
          if (detail.mcpServers.isNotEmpty) ...[
            const SizedBox(height: 8),
            _TagRow(items: detail.mcpServers, color: c.textTertiary),
          ],
          const SizedBox(height: 14),
          _CapLine(
            label: '工具',
            value: detail.tools.isEmpty ? '无' : '${detail.tools.length} 个已启用',
          ),
          if (detail.tools.isNotEmpty) ...[
            const SizedBox(height: 8),
            _TagRow(items: detail.tools, color: c.textTertiary),
          ],
        ],
      ),
    );
  }
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.items, required this.color});

  final List<String> items;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final item in items) Tag(text: item, color: color),
      ],
    );
  }
}

class _CapLine extends StatelessWidget {
  const _CapLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: c.textTertiary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                height: 18 / 12,
                color: c.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelCard extends StatelessWidget {
  const _ChannelCard({required this.detail});

  final ExpertDetail detail;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '通道与定时',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (detail.channels.isEmpty && detail.cronJobs.isEmpty)
            Text(
              '还没有配置通道或定时任务。',
              style: TextStyle(fontSize: 12, color: c.textTertiary),
            )
          else ...[
            if (detail.channels.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ch in detail.channels) Tag(text: ch, color: c.info),
                ],
              ),
            if (detail.cronJobs.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final cron in detail.cronJobs)
                    Tag(text: cron, color: c.warningText),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DocCard extends StatelessWidget {
  const _DocCard({
    required this.title,
    required this.hint,
    required this.content,
  });

  final String title;
  final String hint;
  final String content;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            content.trim().isEmpty ? hint : content,
            maxLines: content.trim().isEmpty ? 2 : 12,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 19 / 12,
              color: content.trim().isEmpty ? c.textTertiary : c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.brand.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          height: 20 / 13,
          color: c.textSecondary,
        ),
      ),
    );
  }
}
