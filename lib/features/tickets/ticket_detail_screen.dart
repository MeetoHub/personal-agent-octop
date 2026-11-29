import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/api/octop_client.dart';
import '../../core/model/api_parse.dart';
import '../../core/model/models.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../settings/settings_common.dart';

class TicketDetailScreen extends ConsumerStatefulWidget {
  const TicketDetailScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  ConsumerState<TicketDetailScreen> createState() =>
      _TicketDetailScreenState();
}

class _TicketDetailScreenState extends ConsumerState<TicketDetailScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  TicketItem? _ticket;
  List<TicketEventItem> _events = const [];
  List<TicketAssignmentItem> _assignments = const [];
  int _artifactCount = 0;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  final _answer = TextEditingController();
  final _change = TextEditingController();
  bool _showChange = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    _change.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final ticket = await _api.getTicket(widget.ticketId);
    final events = await _api.ticketEvents(widget.ticketId);
    final assignments = await _api.ticketAssignments(widget.ticketId);
    final artifacts = await _api.ticketArtifacts(widget.ticketId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (ticket.ok) {
        _ticket = ApiParse.ticket(ticket.body);
      } else {
        _error = reasonOf(ticket);
      }
      _events = events.ok ? ApiParse.ticketEvents(events.body) : const [];
      _assignments =
          assignments.ok ? ApiParse.ticketAssignments(assignments.body) : const [];
      // 产物接口失败时保留旧计数，和原生一致。
      if (artifacts.ok) {
        _artifactCount = _artifactCountOf(artifacts.body);
      }
    });
  }

  Future<void> _act(Future<OctopResponse> Function() action) async {
    setState(() => _busy = true);
    final res = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok) {
      await _load();
    } else {
      setState(() => _error = reasonOf(res));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final t = _ticket;
    final experts = ref.watch(workspaceProvider.select((s) => s.experts));
    final assigneeId = t?.assigneeId ??
        (_assignments.isNotEmpty
            ? _assignments.last.executorAgentId
            : null);
    final executor = _executorLabel(experts, assigneeId);
    final ended = t != null && (t.endedReason != null || t.endedAt != null);
    return SubPage(
      title: t?.title ?? '任务详情',
      subtitle: _shortId(widget.ticketId),
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && t != null) ...[
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: SectionHeader(title: '目标')),
                    Tag(
                      text: _ticketStageLabel(t),
                      color: _ticketStageColor(c, t),
                    ),
                  ],
                ),
                if (t.goal.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    t.goal,
                    style: TextStyle(
                      fontSize: 13,
                      height: 20 / 13,
                      color: c.textSecondary,
                    ),
                  ),
                ],
                if (t.latestReport != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '最近报告：${t.latestReport}',
                    style: TextStyle(fontSize: 12, color: c.textTertiary),
                  ),
                ],
                if (executor != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '执行者：$executor',
                    style: TextStyle(fontSize: 12, color: c.textTertiary),
                  ),
                ],
              ],
            ),
          ),
          if (t.openAttention) ...[
            OctopCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(title: '需要你回答'),
                  const SizedBox(height: 6),
                  Text(
                    t.attentionReason ?? '它在等你确认一件事',
                    style: TextStyle(
                      fontSize: 13,
                      height: 20 / 13,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _ticketField(
                    controller: _answer,
                    hint: '写下你的回答…',
                    maxLines: 2,
                  ),
                  const SizedBox(height: 10),
                  PillButton(
                    text: _busy ? '提交中…' : '提交回答',
                    filled: true,
                    onTap: _busy
                        ? null
                        : () {
                            final text = _answer.text.trim();
                            if (text.isEmpty) return;
                            _act(
                              () => _api.ticketAnswer(widget.ticketId, {
                                'text': text,
                              }),
                            );
                          },
                  ),
                ],
              ),
            ),
          ],
          if ((t.stage == 'person/review' ||
                  t.latestReport == 'ready') &&
              t.reviewStatus != 'approved') ...[
            OctopCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(title: '等你审阅'),
                  const SizedBox(height: 6),
                  Text(
                    '结果已经准备好。通过，或者告诉它要改什么。',
                    style: TextStyle(fontSize: 13, color: c.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      PillButton(
                        text: '通过',
                        filled: true,
                        onTap: _busy
                            ? null
                            : () => _act(
                                  () => _api.ticketReview(
                                    widget.ticketId,
                                    {'decision': 'approve'},
                                  ),
                                ),
                      ),
                      const SizedBox(width: 8),
                      PillButton(
                        text: '要改',
                        filled: false,
                        onTap: () =>
                            setState(() => _showChange = !_showChange),
                      ),
                    ],
                  ),
                  if (_showChange) ...[
                    const SizedBox(height: 10),
                    _ticketField(
                      controller: _change,
                      hint: '哪里要改？',
                      maxLines: 2,
                    ),
                    const SizedBox(height: 8),
                    PillButton(
                      text: _busy ? '提交中…' : '提交修改意见',
                      filled: true,
                      onTap: _busy
                          ? null
                          : () {
                              final comment = _change.text.trim();
                              if (comment.isEmpty) return;
                              _act(
                                () => _api.ticketReview(widget.ticketId, {
                                  'decision': 'changes_requested',
                                  'comment': comment,
                                }),
                              );
                            },
                    ),
                  ],
                ],
              ),
            ),
          ],
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '时间线',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_events.length} 条',
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_events.isEmpty)
                  Text(
                    '还没有事件。',
                    style: TextStyle(fontSize: 12, color: c.textTertiary),
                  )
                else
                  for (final event in _events.skip(_events.length > 30 ? _events.length - 30 : 0).toList().reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(top: 6),
                            decoration: BoxDecoration(
                              color: c.brand,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  event.summary,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 18 / 12,
                                    color: c.textSecondary,
                                  ),
                                ),
                                Text(
                                  '${event.actor} · ${_time(event.at)}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: c.textTertiary,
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
          ),
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: '产物'),
                const SizedBox(height: 6),
                Text(
                  _artifactCount == 0 ? '暂无产物' : '共 $_artifactCount 个产物',
                  style: TextStyle(fontSize: 12, color: c.textTertiary),
                ),
              ],
            ),
          ),
          Row(
            children: [
              if (ended)
                PillButton(
                  text: _busy ? '恢复中…' : '恢复',
                  filled: true,
                  onTap: _busy
                      ? null
                      : () =>
                          _act(() => _api.ticketResume(widget.ticketId)),
                )
              else
                PillButton(
                  text: _busy ? '停止中…' : '停止',
                  filled: false,
                  onTap: _busy
                      ? null
                      : () => _act(() => _api.ticketStop(widget.ticketId)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  String _ticketStageLabel(TicketItem ticket) =>
      _endedLabel(ticket.endedReason) ?? _stageLabel(ticket.stage);

  String? _endedLabel(String? reason) => switch (reason) {
        'completed' => '已完成',
        'stopped' => '已停止',
        'failed' => '已失败',
        _ => null,
      };

  String _stageLabel(String stage) => switch (stage) {
        'working/queued' => '排队中',
        'working' => '进行中',
        'idle' => '等待触发',
        'person/answer' => '等你回答',
        'person/review' => '等你审阅',
        'person/blocked' => '卡住了',
        'person/delivery' => '投递失败',
        _ => stage.trim().isEmpty ? '未知' : stage,
      };

  Color _ticketStageColor(OctopColors c, TicketItem ticket) {
    if (ticket.endedReason == 'completed') return c.success;
    if (ticket.endedReason != null) return c.textTertiary;
    if (ticket.stage.startsWith('person/delivery')) return c.danger;
    if (ticket.stage.startsWith('person/')) return c.warningText;
    if (ticket.stage == 'working') return c.success;
    return c.textTertiary;
  }

  String? _executorLabel(List<Expert> experts, String? id) {
    final raw = (id ?? '').trim();
    if (raw.isEmpty) return null;
    Expert? agent;
    for (final e in experts) {
      if (e.id == raw) {
        agent = e;
        break;
      }
    }
    if (agent == null) return raw;
    final domain = domainLabel(agent.domain);
    return domain != null ? '${agent.name} · $domain' : agent.name;
  }

  int _artifactCountOf(String body) {
    try {
      final root = jsonDecode(body);
      if (root is Map) {
        final items = root['items'];
        if (items is List) return items.length;
      }
    } catch (_) {
      // 解析失败按 0 处理，和原生 getOrDefault(0) 一致。
    }
    return 0;
  }

  String _shortId(String id) => id.length <= 18 ? id : id.substring(0, 18);

  String _time(int at) {
    if (at <= 0) return '—';
    final dt = DateTime.fromMillisecondsSinceEpoch(at * 1000);
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

Widget _ticketField({
  required TextEditingController controller,
  required String hint,
  int maxLines = 1,
}) {
  return Builder(
    builder: (context) {
      final c = context.octop;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: c.surfaceSunken,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.borderInput),
        ),
        child: TextField(
          controller: controller,
          maxLines: maxLines,
          style: TextStyle(fontSize: 14, color: c.textPrimary),
          cursorColor: c.brand,
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            hintText: hint,
            hintStyle: TextStyle(fontSize: 14, color: c.textTertiary),
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
          ),
        ),
      );
    },
  );
}
