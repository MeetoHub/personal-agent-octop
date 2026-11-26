import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/model/api_parse.dart';
import '../../core/model/models.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';

class MemoryScreen extends ConsumerStatefulWidget {
  const MemoryScreen({super.key});

  @override
  ConsumerState<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends ConsumerState<MemoryScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  HumanPortrait? _portrait;
  List<MemoryPromotionItem> _promotions = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  String get _agentId {
    final ws = ref.read(workspaceProvider);
    for (final e in ws.experts) {
      if (e.isRootAgent) return e.id;
    }
    return ws.activeAgentId;
  }

  Future<void> _load() async {
    final agentId = _agentId;
    if (agentId.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final portraitRes = await _api.humanPortrait(agentId);
      final promotionRes = await _api.memoryPromotions();
      if (!mounted) return;
      setState(() {
        _portrait = portraitRes.ok
            ? ApiParse.humanPortrait(portraitRes.body)
            : null;
        _promotions = promotionRes.ok
            ? ApiParse.memoryPromotions(promotionRes.body)
            : const [];
        _loading = false;
        if (!portraitRes.ok && !promotionRes.ok) {
          _error = '记忆接口没有返回 200，可能是令牌过期。';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _decide(MemoryPromotionItem item, bool approve) async {
    final res = approve
        ? await _api.approveMemoryPromotion(item.id)
        : await _api.rejectMemoryPromotion(item.id);
    if (!mounted) return;
    if (res.ok) {
      setState(() {
        _promotions =
            _promotions.where((e) => e.id != item.id).toList(growable: false);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('操作失败，请稍后再试')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final workspace = ref.watch(workspaceProvider);
    return RefreshIndicator(
      onRefresh: _load,
      color: c.brand,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          18,
          MediaQuery.paddingOf(context).top + 20,
          18,
          120,
        ),
        children: [
          const PageHeader(title: '记忆', subtitle: '关于你与知识库'),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _Notice(text: _error!),
          ],
          if (_loading) ...[
            const SizedBox(height: 24),
            Center(
              child: Text(
                '加载中…',
                style: TextStyle(fontSize: 13, color: c.textTertiary),
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            _PortraitCard(
              portrait: _portrait,
              onEntity: (id) => _showEntity(context, id),
            ),
            if (_promotions.isNotEmpty) ...[
              const SizedBox(height: 16),
              SectionHeader(
                title: '待确认的记忆',
                trailing: '${_promotions.length} 条',
              ),
              const SizedBox(height: 8),
              Glass(
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var i = 0; i < _promotions.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            thickness: 1,
                            indent: 16,
                            endIndent: 16,
                            color: c.borderSecondary,
                          ),
                        _PromotionRow(
                          item: _promotions[i],
                          onApprove: () => _decide(_promotions[i], true),
                          onReject: () => _decide(_promotions[i], false),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '知识库',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  '${workspace.library.length} 个库',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.brand,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (workspace.library.isEmpty)
              const EmptyHint(text: '还没有知识库。')
            else
              _KnowledgeGrid(
                items: workspace.library,
                onOpen: (item) => context.push('/knowledge/${item.id}'),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _showEntity(BuildContext context, String entityId) async {
    final c = context.octop;
    final agentId = _agentId;
    if (agentId.isEmpty) return;
    final res = await _api.getEntity(agentId, entityId);
    if (!context.mounted) return;
    final profile = res.ok ? ApiParse.entityProfile(res.body) : null;
    final facts = res.ok ? ApiParse.entityFacts(res.body) : const <EntityFact>[];
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgElevated,
        title: Text(
          profile?.name ?? '实体',
          style: TextStyle(color: c.textPrimary),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (profile != null) ...[
                Text(
                  '${profile.type} · ${profile.atomCount} 条记忆',
                  style: TextStyle(fontSize: 12, color: c.textTertiary),
                ),
                if (profile.summary.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    profile.summary,
                    style: TextStyle(
                      fontSize: 13,
                      height: 20 / 13,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ],
              for (final fact in facts.take(10)) ...[
                const SizedBox(height: 8),
                Text(
                  '· ${fact.text}',
                  style: TextStyle(
                    fontSize: 13,
                    height: 19 / 13,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

class _PortraitCard extends StatelessWidget {
  const _PortraitCard({required this.portrait, required this.onEntity});

  final HumanPortrait? portrait;
  final ValueChanged<String> onEntity;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final segments = portrait?.segments ?? const <PortraitSegment>[];
    return Glass(
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '关于你',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    color: c.warningText,
                  ),
                ),
                const Spacer(),
                if (portrait?.exists == true)
                  Text(
                    portrait!.source,
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (segments.isNotEmpty)
              _SegmentsText(segments: segments, onEntity: onEntity)
            else
              Text(
                portrait?.text.trim().isNotEmpty == true
                    ? portrait!.text
                    : '在对话里说说你身边的人和事，我会慢慢记住。',
                style: TextStyle(
                  fontSize: 14,
                  height: 22 / 14,
                  color: c.textPrimary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentsText extends StatefulWidget {
  const _SegmentsText({required this.segments, required this.onEntity});

  final List<PortraitSegment> segments;
  final ValueChanged<String> onEntity;

  @override
  State<_SegmentsText> createState() => _SegmentsTextState();
}

class _SegmentsTextState extends State<_SegmentsText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final spans = <InlineSpan>[];
    for (final seg in widget.segments) {
      if (seg.entityId == null) {
        spans.add(TextSpan(text: seg.text));
      } else {
        final recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onEntity(seg.entityId!);
        _recognizers.add(recognizer);
        spans.add(
          TextSpan(
            text: seg.text,
            recognizer: recognizer,
            style: TextStyle(
              color: c.brand,
              decoration: TextDecoration.underline,
              decorationColor: c.brand,
            ),
          ),
        );
      }
    }
    return Text.rich(
      TextSpan(
        children: spans,
        style: TextStyle(
          fontSize: 14,
          height: 22 / 14,
          color: c.textPrimary,
        ),
      ),
    );
  }
}

class _PromotionRow extends StatelessWidget {
  const _PromotionRow({
    required this.item,
    required this.onApprove,
    required this.onReject,
  });

  final MemoryPromotionItem item;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.text,
            style: TextStyle(
              fontSize: 14,
              height: 21 / 14,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Tag(text: item.kind, color: c.brand),
              const Spacer(),
              PillButton(text: '忽略', filled: false, onTap: onReject),
              const SizedBox(width: 8),
              PillButton(text: '记下', filled: true, onTap: onApprove),
            ],
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.warningText.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, color: c.textSecondary),
      ),
    );
  }
}


class _KnowledgeGrid extends StatelessWidget {
  const _KnowledgeGrid({required this.items, required this.onOpen});

  final List<LibraryItem> items;
  final ValueChanged<LibraryItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final left = <Widget>[];
    final right = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final card = Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _KnowledgeFolderCard(
          item: items[i],
          index: i,
          onTap: () => onOpen(items[i]),
        ),
      );
      (i.isEven ? left : right).add(card);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Column(children: left)),
        const SizedBox(width: 12),
        Expanded(child: Column(children: right)),
      ],
    );
  }
}

class _KnowledgeFolderCard extends StatelessWidget {
  const _KnowledgeFolderCard({
    required this.item,
    required this.index,
    required this.onTap,
  });

  final LibraryItem item;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final tint = folderTint(index);
    final desc = item.snippet.trim();
    return Pressable(
      scaleDown: 0.985,
      onTap: onTap,
      child: Glass(
        borderRadius: BorderRadius.circular(26),
        tint: tint,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: c.isDark ? 0.20 : 0.14),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: c.isDark ? 0.10 : 0.55,
                        ),
                      ),
                    ),
                    child: Center(
                      child: OctopIcon('folder', size: 26, color: tint),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.title.isEmpty ? '未命名知识库' : item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 21 / 16,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              if (desc.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  desc,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 18 / 12,
                    color: c.textTertiary,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  const Spacer(),
                  Text(
                    _updatedLabel(item.updatedAtMillis),
                    style: TextStyle(fontSize: 9, color: c.textTertiary),
                  ),
                  const SizedBox(width: 4),
                  OctopIcon('arrow-up-right', size: 14, color: tint),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _updatedLabel(int raw) {
    if (raw <= 0) return '知识库';
    final millis = raw > 1000000000000 ? raw : raw * 1000;
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} 更新';
  }
}
