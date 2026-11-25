import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/api/octop_client.dart';
import '../../core/model/api_parse.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/session_controller.dart';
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
    return SubPage(
      title: '工单',
      subtitle: t?.title ?? widget.ticketId,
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
                    Expanded(
                      child: Text(
                        t.title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    Tag(text: t.stage, color: _stageColor(c, t.stage)),
                  ],
                ),
                if (t.goal.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    t.goal,
                    style: TextStyle(
                      fontSize: 13,
                      height: 20 / 13,
                      color: c.textSecondary,
                    ),
                  ),
                ],
                if (t.latestReport?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.bgSecondary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      t.latestReport!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 19 / 12,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (t.stage.startsWith('person/')) ...[
            OctopCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '需要你回答',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _ticketField(
                    controller: _answer,
                    hint: '写下你的回答…',
                    maxLines: 3,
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
                  Text(
                    '等你审阅',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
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
                      maxLines: 3,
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
          if (_assignments.isNotEmpty)
            OctopCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '执行者',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final a in _assignments)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${a.executorAgentId} · ${a.status}',
                        style: TextStyle(fontSize: 12, color: c.textSecondary),
                      ),
                    ),
                ],
              ),
            ),
          Row(
            children: [
              PillButton(
                text: '停止',
                filled: false,
                onTap: _busy
                    ? null
                    : () =>
                        _act(() => _api.ticketStop(widget.ticketId)),
              ),
              const SizedBox(width: 8),
              PillButton(
                text: '恢复',
                filled: false,
                onTap: _busy
                    ? null
                    : () =>
                        _act(() => _api.ticketResume(widget.ticketId)),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Color _stageColor(OctopColors c, String stage) {
    if (stage.startsWith('person/')) return c.warningText;
    if (stage.contains('done') || stage.contains('closed')) return c.success;
    if (stage.contains('fail')) return c.danger;
    return c.brand;
  }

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
