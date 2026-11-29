import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/knowledge_v2_api.dart';
import '../../core/api/octop_api.dart';
import '../../core/model/api_parse.dart';
import '../../core/sync/sync_repository.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expert_avatar.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';
import '../../widgets/markdown/octop_markdown.dart';
import '../settings/settings_common.dart';

class MemoryScreen extends ConsumerStatefulWidget {
  const MemoryScreen({super.key});

  @override
  ConsumerState<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends ConsumerState<MemoryScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  late final KnowledgeV2Api _knowledgeV2 = KnowledgeV2Api(
    ref.read(octopClientProvider),
  );

  HumanPortrait? _portrait;
  List<MemoryPromotionItem> _promotions = const [];
  List<_KnowledgeCard>? _knowledge;
  String? _knowledgeError;
  final Set<String> _busy = <String>{};
  String? _error;
  String? _actionError;
  bool _loading = true;
  int _loadToken = 0;
  String _loadedAgentId = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  String get _agentId => _rootAgentIdOf(ref.read(workspaceProvider));

  String _rootAgentIdOf(WorkspaceState ws) {
    for (final e in ws.experts) {
      if (e.isRootAgent) return e.id;
    }
    return ws.activeAgentId;
  }

  Future<void> _load() async {
    final agentId = _agentId;
    if (agentId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final token = ++_loadToken;
    _loadedAgentId = agentId;
    setState(() {
      _loading = true;
      _error = null;
      _actionError = null;
      _knowledgeError = null;
    });
    try {
      final portraitRes = await _api.humanPortrait(agentId);
      var parsedPortrait = portraitRes.ok
          ? ApiParse.humanPortrait(portraitRes.body)
          : null;
      // portrait 里的 [[实体|显示]] 需要 terminal 实体列表来补 id。
      if (parsedPortrait != null &&
          parsedPortrait.segments.every((s) => s.entityId == null) &&
          parsedPortrait.text.contains('[[')) {
        final entityRes = await _api.terminalEntities(agentId);
        if (entityRes.ok) {
          parsedPortrait = ApiParse.linkPortrait(
            parsedPortrait,
            ApiParse.terminalItems(entityRes.body),
          );
        }
      }
      final fallbackPortrait = parsedPortrait == null
          ? await _buildLocalPortrait(_api, agentId)
          : null;
      final promotionRes = await _api.memoryPromotions();
      final overviewRes = await _knowledgeV2.overview();
      final knowledge = overviewRes.ok
          ? _parseKnowledgeOverview(overviewRes.body)
          : null;
      final knowledgeError = !overviewRes.ok
          ? reasonOf(overviewRes)
          : knowledge == null
          ? '知识库返回格式不对'
          : null;

      if (!mounted || token != _loadToken) return;
      setState(() {
        _portrait =
            parsedPortrait ??
            (fallbackPortrait == null
                ? null
                : HumanPortrait(
                    text: fallbackPortrait,
                    source: 'memory_bootstrap',
                    exists: false,
                  ));
        _promotions = promotionRes.ok
            ? ApiParse.memoryPromotions(promotionRes.body)
            : const [];
        _error = parsedPortrait != null || fallbackPortrait != null
            ? null
            : reasonOf(portraitRes);
        _knowledge = knowledge;
        _knowledgeError = knowledgeError;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loading = false;
        _error = '$e';
        _knowledge = null;
        _knowledgeError = '$e';
      });
    }
  }

  Future<void> _decide(MemoryPromotionItem item, bool approve) async {
    if (_busy.contains(item.id)) return;
    setState(() {
      _busy.add(item.id);
      _actionError = null;
    });
    final res = approve
        ? await _api.approveMemoryPromotion(item.id)
        : await _api.rejectMemoryPromotion(item.id);
    if (!mounted) return;
    setState(() => _busy.remove(item.id));
    if (res.ok) {
      await _load();
      return;
    }
    setState(() => _actionError = '没处理成功：${reasonOf(res)}');
  }

  void _showEntity(String entityId) {
    final agentId = _agentId;
    if (agentId.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (_) =>
          _EntityDialog(api: _api, agentId: agentId, entityId: entityId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    // 专家列表可能比本页晚到；根 agent 一出现就补一次加载。
    ref.listen<WorkspaceState>(workspaceProvider, (previous, next) {
      final id = _rootAgentIdOf(next);
      if (id.isNotEmpty && id != _loadedAgentId) {
        Future.microtask(_load);
      }
    });
    return RefreshIndicator(
      onRefresh: _load,
      color: c.brand,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          18,
          MediaQuery.paddingOf(context).top + 20,
          18,
          32,
        ),
        children: [
          PageHeader(
            title: '记忆',
            subtitle: '关于你，以及我记住的事',
            trailing: PillButton(text: '刷新', filled: false, onTap: _load),
          ),
          if (_loading && _portrait == null && _knowledge == null) ...[
            const SizedBox(height: 24),
            Center(
              child: Text(
                '正在回想…',
                style: TextStyle(fontSize: 13, color: c.textTertiary),
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            _PortraitCard(
              portrait: _portrait,
              error: _error,
              onEntity: _showEntity,
            ),
            if (_actionError != null) ...[
              const SizedBox(height: 12),
              _InlineNotice(text: _actionError!),
            ],
            if (_promotions.isNotEmpty) ...[
              const SizedBox(height: 12),
              _PromotionsCard(
                items: _promotions,
                busy: _busy,
                onDecide: _decide,
              ),
            ],
            _KnowledgeSection(
              knowledge: _knowledge,
              error: _knowledgeError,
              onOpen: (id) => context.push('/knowledge/$id'),
              onRefresh: _load,
            ),
          ],
        ],
      ),
    );
  }
}

/// 画像接口为空时，用四张 terminal 卡片拼一段本地画像。
Future<String?> _buildLocalPortrait(OctopApi api, String agentId) async {
  final aboutRes = await api.terminalAboutMe(agentId);
  final toldRes = await api.terminalThingsYouToldMe(agentId);
  final focusRes = await api.terminalCurrentFocus(agentId);
  final entitiesRes = await api.terminalEntities(agentId);
  final responses = [aboutRes, toldRes, focusRes, entitiesRes];
  if (!responses.any((res) => res.ok)) return null;

  List<String> strings(List<TerminalMemoryItem> items, int limit) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in items) {
      final raw = item.body.trim().isEmpty ? item.title : item.body;
      final text = raw.trim();
      if (text.isEmpty || !seen.add(text)) continue;
      out.add(text);
      if (out.length >= limit) break;
    }
    return out;
  }

  final prefs = strings(ApiParse.terminalItems(aboutRes.body), 3);
  final told = strings(ApiParse.terminalItems(toldRes.body), 3);
  final focus = strings(ApiParse.terminalItems(focusRes.body), 2);
  // 实体的 title 才是人名/项目名，body 是「type · count」，不能当画像。
  final seenEntities = <String>{};
  final entities = <String>[];
  for (final item in ApiParse.terminalItems(entitiesRes.body)) {
    final title = item.title.trim();
    if (title.isEmpty || !seenEntities.add(title)) continue;
    entities.add(title);
    if (entities.length >= 4) break;
  }
  if (prefs.isEmpty && told.isEmpty && focus.isEmpty && entities.isEmpty) {
    return '我们还没聊够。多告诉我一些你的偏好、家人和正在做的事，我会慢慢把你这个人记清楚。';
  }

  String sentence(String prefix, List<String> items) {
    if (items.isEmpty) return '';
    if (items.length == 1) return '$prefix${items[0]}。';
    return '$prefix${items.sublist(0, items.length - 1).join('、')}和${items.last}。';
  }

  final buffer = StringBuffer()
    ..write(sentence('从我们的聊天里，我感觉你比较在意', prefs))
    ..write(sentence('你亲口告诉过我', told))
    ..write(sentence('你在意的人或事包括', entities))
    ..write(sentence('最近你在关注', focus))
    ..write('这还只是初步印象，继续聊会越来越准。');
  return buffer.toString();
}

// ── 知识库 v2 overview ──────────────────────────────────

class _KnowledgeCard {
  const _KnowledgeCard({
    required this.id,
    required this.name,
    required this.description,
    required this.updatedAt,
    this.agents = const [],
  });

  final String id;
  final String name;
  final String description;
  final int updatedAt;
  final List<_KnowledgeAgent> agents;
}

class _KnowledgeAgent {
  const _KnowledgeAgent({
    required this.id,
    required this.name,
    required this.iconUrl,
    required this.iconName,
    required this.color,
  });

  final String id;
  final String name;
  final String iconUrl;
  final String iconName;
  final String color;
}

List<_KnowledgeCard>? _parseKnowledgeOverview(String body) {
  try {
    final root = jsonDecode(body);
    if (root is! Map) return null;
    final arr = root['collections'];
    if (arr is! List) return const <_KnowledgeCard>[];
    final out = <_KnowledgeCard>[];
    for (final raw in arr) {
      if (raw is! Map) continue;
      final o = Map<String, dynamic>.from(raw);
      final id = _textOf(o['collection_id']).trim();
      if (id.isEmpty) continue;
      final description = _textOf(o['description']).trim().isNotEmpty
          ? _textOf(o['description'])
          : _textOf(o['summary']);
      out.add(
        _KnowledgeCard(
          id: id,
          name: _textOf(o['name']),
          description: description,
          updatedAt: _intOf(o['updated_at']),
          agents: _knowledgeAgentsOf(o),
        ),
      );
    }
    return out;
  } catch (_) {
    return null;
  }
}

/// 与 KnowledgeScreen.kt 的 kbAvailableAgents 一致：owner 在前，grant 在后。
List<_KnowledgeAgent> _knowledgeAgentsOf(Map<String, dynamic> base) {
  final out = <_KnowledgeAgent>[];
  final ownerType = _textOf(base['owner_type']).trim();
  final ownerId = _textOf(base['owner_agent_id']).trim();
  if (ownerType == 'agent' || ownerId.isNotEmpty) {
    out.add(
      _KnowledgeAgent(
        id: ownerId,
        name: _textOf(base['owner_agent_name']),
        iconUrl: _textOf(base['owner_agent_icon_url']),
        iconName: _textOf(base['owner_agent_icon_name']),
        color: _textOf(base['owner_agent_color']),
      ),
    );
  }
  final grants = base['agent_grants'];
  if (grants is List) {
    for (final raw in grants) {
      if (raw is! Map) continue;
      final o = Map<String, dynamic>.from(raw);
      final id = _textOf(o['agent_id']).trim();
      if (id.isEmpty) continue;
      out.add(
        _KnowledgeAgent(
          id: id,
          name: _textOf(o['agent_name']),
          iconUrl: _textOf(o['agent_icon_url']),
          iconName: _textOf(o['agent_icon_name']),
          color: _textOf(o['agent_color']),
        ),
      );
    }
  }
  return out;
}

String _textOf(Object? value) {
  if (value == null) return '';
  final text = value is String ? value : '$value';
  return text == 'null' ? '' : text;
}

int _intOf(Object? value, [int fallback = 0]) {
  if (value is num) return value.toInt();
  final text = _textOf(value).trim();
  return int.tryParse(text) ?? fallback;
}

Color _knowledgeAgentColor(String raw) {
  final text = raw.trim();
  if (text.startsWith('#')) {
    var hex = text.substring(1);
    if (hex.length == 6) hex = 'FF$hex';
    final value = int.tryParse(hex, radix: 16);
    if (value != null) return Color(value);
  }
  return folderTint(0);
}

String _updatedLabel(int raw) {
  if (raw <= 0) return '';
  final millis = raw > 1000000000000 ? raw : raw * 1000;
  final dt = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')} 更新';
}

class _KnowledgeSection extends StatelessWidget {
  const _KnowledgeSection({
    required this.knowledge,
    required this.error,
    required this.onOpen,
    required this.onRefresh,
  });

  final List<_KnowledgeCard>? knowledge;
  final String? error;
  final ValueChanged<String> onOpen;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final list = knowledge ?? const <_KnowledgeCard>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, left: 2, right: 2),
          child: Row(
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
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                child: Text(
                  '${list.length} 个库',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.brand,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (knowledge == null && error != null)
          _KnowledgeStateCard(
            text: '知识库没取到：$error',
            action: '重试',
            onAction: onRefresh,
          )
        else if (knowledge == null)
          const _KnowledgeStateCard(text: '正在翻你的知识库…')
        else if (list.isEmpty)
          _EmptyKnowledgeCard(onRefresh: onRefresh)
        else
          _KnowledgeGrid(items: list, onOpen: onOpen),
      ],
    );
  }
}

class _KnowledgeGrid extends StatelessWidget {
  const _KnowledgeGrid({required this.items, required this.onOpen});

  final List<_KnowledgeCard> items;
  final ValueChanged<String> onOpen;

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
          onTap: () => onOpen(items[i].id),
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

  final _KnowledgeCard item;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final tint = folderTint(index);
    final name = item.name.trim().isEmpty ? '未命名知识库' : item.name;
    final desc = item.description.trim();
    final updated = _updatedLabel(item.updatedAt);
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
                crossAxisAlignment: CrossAxisAlignment.center,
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 21 / 16,
                            color: c.textPrimary,
                          ),
                        ),
                        if (item.agents.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (
                                  var i = 0;
                                  i < item.agents.length;
                                  i++
                                ) ...[
                                  if (i > 0) const SizedBox(width: 4),
                                  ExpertAvatar(
                                    iconUrl: item.agents[i].iconUrl.isEmpty
                                        ? null
                                        : item.agents[i].iconUrl,
                                    iconName: item.agents[i].iconName.isEmpty
                                        ? null
                                        : item.agents[i].iconName,
                                    accent: _knowledgeAgentColor(
                                      item.agents[i].color,
                                    ),
                                    slot: 20,
                                    imageLoader: (url) =>
                                        SyncRepository().imageBytes(url),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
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
                    updated.isEmpty ? '知识库' : updated,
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
}

class _KnowledgeStateCard extends StatelessWidget {
  const _KnowledgeStateCard({required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Glass(
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 20 / 13,
                color: c.textSecondary,
              ),
            ),
            if (action != null && onAction != null) ...[
              const SizedBox(height: 14),
              Pressable(
                onTap: onAction,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                  child: Text(
                    action!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyKnowledgeCard extends StatelessWidget {
  const _EmptyKnowledgeCard({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final tint = const Color(0xFF4C8DFF);
    return Glass(
      borderRadius: BorderRadius.circular(26),
      tint: tint,
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: OctopIcon('folder-plus', size: 28, color: tint),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '还没有知识库',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '在网页端建一个库、丢几份文档进去，手机上就能像翻文件夹一样看。',
              style: TextStyle(
                fontSize: 12,
                height: 19 / 12,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Pressable(
              onTap: onRefresh,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
                child: Text(
                  '刷新看看',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 关于我 / 等你确认 ───────────────────────────────────

class _PortraitCard extends StatelessWidget {
  const _PortraitCard({
    required this.portrait,
    required this.error,
    required this.onEntity,
  });

  final HumanPortrait? portrait;
  final String? error;
  final ValueChanged<String> onEntity;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final segments = portrait?.segments ?? const <PortraitSegment>[];
    final rawText = portrait?.text ?? '';
    final bodyText = rawText.trim().isNotEmpty
        ? rawText
        : (error ?? '我们还没聊够。多告诉我一些你自己，我会慢慢把你记清楚。');
    return Glass(
      borderRadius: BorderRadius.circular(26),
      tint: c.brand,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: c.brand.withValues(alpha: c.isDark ? 0.20 : 0.13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: TabIcon(TabGlyph.memory, color: c.brand, size: 20),
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '关于我',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      portrait?.source.trim() == 'memory_bootstrap'
                          ? '初步印象，继续聊会越来越准'
                          : '我会随着相处不断修正',
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (segments.isNotEmpty)
              _SegmentsText(segments: segments, onEntity: onEntity)
            else
              Text(
                bodyText,
                style: TextStyle(
                  fontSize: 15,
                  height: 24 / 15,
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
              fontWeight: FontWeight.w600,
              backgroundColor: c.brand.withValues(
                alpha: c.isDark ? 0.18 : 0.10,
              ),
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
        style: TextStyle(fontSize: 15, height: 24 / 15, color: c.textPrimary),
      ),
    );
  }
}

class _PromotionsCard extends StatelessWidget {
  const _PromotionsCard({
    required this.items,
    required this.busy,
    required this.onDecide,
  });

  final List<MemoryPromotionItem> items;
  final Set<String> busy;
  final void Function(MemoryPromotionItem item, bool approve) onDecide;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Glass(
      borderRadius: BorderRadius.circular(24),
      tint: c.warningText,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: c.warningText.withValues(
                      alpha: c.isDark ? 0.20 : 0.13,
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: OctopIcon(
                      'sparkles',
                      size: 18,
                      color: c.warningText,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '等你确认',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      'worker 想把这几条记进你的档案',
                      style: TextStyle(fontSize: 11, color: c.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
            for (final item in items) ...[
              const SizedBox(height: 12),
              Container(
                height: 1,
                color: Colors.white.withValues(alpha: c.isDark ? 0.10 : 0.60),
              ),
              const SizedBox(height: 10),
              Text(
                item.text,
                style: TextStyle(
                  fontSize: 13,
                  height: 20 / 13,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _label(item),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PillButton(
                    text: busy.contains(item.id) ? '处理中…' : '记下',
                    filled: true,
                    onTap: () => onDecide(item, true),
                  ),
                  const SizedBox(width: 8),
                  PillButton(
                    text: '忽略',
                    filled: false,
                    onTap: () => onDecide(item, false),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _label(MemoryPromotionItem item) {
    final kind = switch (item.kind.toLowerCase()) {
      'preference' => '偏好',
      'fact' => '事实',
      'decision' => '决定',
      'task' => '任务',
      _ => '',
    };
    final importance = switch (item.importance.toLowerCase()) {
      'high' => '重要',
      'medium' => '一般',
      'low' => '次要',
      _ => '',
    };
    return [kind, importance].where((e) => e.isNotEmpty).join(' · ');
  }
}

class _InlineNotice extends StatelessWidget {
  const _InlineNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, height: 17 / 11, color: c.danger),
      ),
    );
  }
}

// ── 实体档案弹窗 ───────────────────────────────────────

class _EntityDialog extends StatefulWidget {
  const _EntityDialog({
    required this.api,
    required this.agentId,
    required this.entityId,
  });

  final OctopApi api;
  final String agentId;
  final String entityId;

  @override
  State<_EntityDialog> createState() => _EntityDialogState();
}

class _EntityDialogState extends State<_EntityDialog> {
  EntityProfile? _profile;
  List<EntityFact> _facts = const [];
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
      _profile = null;
      _facts = const [];
    });
    final profileRes = await widget.api.getEntity(
      widget.agentId,
      widget.entityId,
    );
    final factsRes = await widget.api.listAtoms(widget.agentId, {
      'entity_id': widget.entityId,
      'limit': 20,
    });
    if (!mounted) return;
    setState(() {
      if (!profileRes.ok) {
        _error = reasonOf(profileRes);
      } else {
        _profile = ApiParse.entityProfile(profileRes.body);
      }
      if (factsRes.ok) {
        _facts = ApiParse.entityFacts(factsRes.body);
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final profile = _profile;
    final type = _entityTypeLabel(profile?.type);
    final children = <Widget>[];
    if (_loading) {
      children.add(
        Text(
          '正在打开这个人的档案…',
          style: TextStyle(fontSize: 12, color: c.textSecondary),
        ),
      );
    } else if (_error != null) {
      children.add(
        Text(
          '没打开：$_error',
          style: TextStyle(fontSize: 12, color: c.textSecondary),
        ),
      );
    } else if (profile != null) {
      if (profile.headline.trim().isNotEmpty) {
        children.add(
          Text(
            profile.headline,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: c.textSecondary,
            ),
          ),
        );
      }
      if (profile.summary.trim().isNotEmpty) {
        children.add(
          OctopMarkdown(text: profile.summary, fontSize: 13, lineHeight: 20),
        );
      }
      if (_facts.isNotEmpty) {
        children.add(const SizedBox(height: 4));
        children.add(
          Text(
            '我记住的',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
        );
        for (final fact in _facts) {
          children.add(
            Text(
              '· ${fact.text}',
              style: TextStyle(
                fontSize: 12,
                height: 18 / 12,
                color: c.textSecondary,
              ),
            ),
          );
        }
      } else if (profile.summary.trim().isEmpty) {
        children.add(
          Text(
            '还没有更详细的档案。',
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
        );
      }
    }

    return AlertDialog(
      backgroundColor: c.bgElevated,
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      title: Row(
        children: [
          OctopIcon('user', size: 18, color: c.brand),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              profile?.name ?? '人物',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
          if (type.trim().isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(type, style: TextStyle(fontSize: 10, color: c.textTertiary)),
          ],
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _spaced(children, 8),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

List<Widget> _spaced(List<Widget> items, double gap) {
  final out = <Widget>[];
  for (var i = 0; i < items.length; i++) {
    if (i > 0) out.add(SizedBox(height: gap));
    out.add(items[i]);
  }
  return out;
}

String _entityTypeLabel(String? type) {
  return switch (type?.trim().toLowerCase()) {
    'person' => '人物',
    'user' => '你',
    'project' => '项目',
    'task' => '事情',
    'fact' => '事实',
    'decision' => '决定',
    _ => type ?? '',
  };
}
