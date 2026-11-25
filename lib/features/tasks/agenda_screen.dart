import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/model/models.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/agenda_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../settings/settings_common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/hub_icons.dart';

class AgendaScreen extends ConsumerStatefulWidget {
  const AgendaScreen({super.key});

  @override
  ConsumerState<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends ConsumerState<AgendaScreen> {
  final _newTitle = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _newTitle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final agenda = ref.watch(agendaProvider);
    final workspace = ref.watch(workspaceProvider);
    final controller = ref.read(agendaProvider.notifier);

    final pending = agenda.items.where((e) => !e.done).toList(growable: false);
    final done = agenda.items.where((e) => e.done).toList(growable: false);
    final today = pending.where((e) => _isTodayOrPast(e.dueAt)).toList();
    final later = pending
        .where((e) => e.dueAt > 0 && !_isTodayOrPast(e.dueAt))
        .toList();
    final noTime = pending.where((e) => e.dueAt == 0).toList();

    return RefreshIndicator(
      onRefresh: controller.load,
      color: c.brand,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          18,
          MediaQuery.paddingOf(context).top + 20,
          18,
          120,
        ),
        children: [
          Row(
            children: [
              const PageHeader(title: '任务'),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: c.brand.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  DateFormat('MM-dd').format(DateTime.now()),
                  style: TextStyle(fontSize: 11, color: c.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Glass(
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newTitle,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _add(),
                      style: TextStyle(fontSize: 14, color: c.textPrimary),
                      cursorColor: c.brand,
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '加一件要办的事…',
                        hintStyle:
                            TextStyle(fontSize: 14, color: c.textTertiary),
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  Pressable(
                    onTap: _adding ? null : _add,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: c.brand,
                        shape: BoxShape.circle,
                      ),
                      child: _adding
                          ? Padding(
                              padding: const EdgeInsets.all(9),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.onBrand,
                              ),
                            )
                          : Icon(Icons.add, size: 18, color: c.onBrand),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (agenda.error != null) ...[
            const SizedBox(height: 12),
            ErrorBlock(reason: agenda.error!, onRetry: controller.load),
          ],
          if (today.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionHeader(title: '今天', trailing: '${today.length} 件'),
            const SizedBox(height: 8),
            _AgendaGroup(items: today, onToggle: controller.toggle),
          ],
          if (later.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionHeader(title: '之后', trailing: '${later.length} 件'),
            const SizedBox(height: 8),
            _AgendaGroup(items: later, onToggle: controller.toggle),
          ],
          if (noTime.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionHeader(title: '没定时间', trailing: '${noTime.length} 件'),
            const SizedBox(height: 8),
            _AgendaGroup(items: noTime, onToggle: controller.toggle),
          ],
          if (!agenda.loading && pending.isEmpty) ...[
            const SizedBox(height: 16),
            const EmptyHint(text: '今天没有要办的事。'),
          ],
          if (done.isNotEmpty) ...[
            const SizedBox(height: 16),
            Pressable(
              onTap: () => controller.setShowDone(!agenda.showDone),
              child: SectionHeader(
                title: '已完成',
                trailing: agenda.showDone ? '收起' : '${done.length} 件',
              ),
            ),
            if (agenda.showDone) ...[
              const SizedBox(height: 8),
              _AgendaGroup(items: done, onToggle: controller.toggle),
            ],
          ],
          const SizedBox(height: 22),
          Row(
            children: [
              const SectionHeader(title: '定时任务'),
              const Spacer(),
              Pressable(
                onTap: () => context.push('/schedule'),
                child: Text(
                  '全部 ›',
                  style: TextStyle(fontSize: 12, color: c.textTertiary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (workspace.schedules.isEmpty)
            const EmptyHint(text: '还没有定时任务。')
          else
            Glass(
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < workspace.schedules.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          indent: 16,
                          endIndent: 16,
                          color: c.borderSecondary,
                        ),
                      _ScheduleRow(
                        item: workspace.schedules[i],
                        onToggle: (v) => controller.setScheduleEnabled(
                          workspace.schedules[i],
                          v,
                        ),
                        onRun: () =>
                            controller.runScheduleNow(workspace.schedules[i]),
                        onDelete: () => _confirmDelete(
                          context,
                          workspace.schedules[i],
                          controller,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (agenda.loading) ...[
            const SizedBox(height: 16),
            const LoadingBlock(),
          ],
        ],
      ),
    );
  }

  bool _isTodayOrPast(int dueAt) {
    if (dueAt <= 0) return false;
    final due = DateTime.fromMillisecondsSinceEpoch(dueAt);
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
    return !due.isAfter(end);
  }

  Future<void> _add() async {
    final text = _newTitle.text;
    if (text.trim().isEmpty) return;
    setState(() => _adding = true);
    final ok = await ref.read(agendaProvider.notifier).add(text);
    if (!mounted) return;
    setState(() => _adding = false);
    if (ok) _newTitle.clear();
  }

  Future<void> _confirmDelete(
    BuildContext context,
    ScheduleItem item,
    AgendaController controller,
  ) async {
    final c = context.octop;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgElevated,
        title: Text('删除定时任务？', style: TextStyle(color: c.textPrimary)),
        content: Text(
          '「${item.name}」删除后不能恢复。',
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('删除', style: TextStyle(color: c.danger)),
          ),
        ],
      ),
    );
    if (ok == true) await controller.deleteSchedule(item);
  }
}

class _AgendaGroup extends StatelessWidget {
  const _AgendaGroup({required this.items, required this.onToggle});

  final List<AgendaItem> items;
  final ValueChanged<AgendaItem> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Glass(
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: 52,
                  endIndent: 16,
                  color: c.borderSecondary,
                ),
              _AgendaRow(item: items[i], onToggle: () => onToggle(items[i])),
            ],
          ],
        ),
      ),
    );
  }
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.item, required this.onToggle});

  final AgendaItem item;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final due = _dueLabel(item.dueAt);
    return Pressable(
      onTap: onToggle,
      scaleDown: 0.99,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: item.done ? c.brand : Colors.transparent,
                border: Border.all(
                  color: item.done ? c.brand : c.borderInput,
                  width: 1.5,
                ),
              ),
              child: item.done
                  ? Icon(Icons.check, size: 13, color: c.onBrand)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 15,
                      height: 22 / 15,
                      color: item.done ? c.textTertiary : c.textPrimary,
                      decoration:
                          item.done ? TextDecoration.lineThrough : null,
                      decorationColor: c.textTertiary,
                    ),
                  ),
                  if (due != null || item.note.trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (due != null) due,
                        if (item.note.trim().isNotEmpty) item.note.trim(),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ],
              ),
            ),
            if (item.assignedBy.isNotEmpty && item.assignedBy != 'user')
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Tag(text: '管家安排', color: c.brand),
              ),
          ],
        ),
      ),
    );
  }

  String? _dueLabel(int dueAt) {
    if (dueAt <= 0) return null;
    final due = DateTime.fromMillisecondsSinceEpoch(dueAt);
    final now = DateTime.now();
    final sameDay =
        due.year == now.year && due.month == now.month && due.day == now.day;
    if (sameDay) return '今天 ${DateFormat('HH:mm').format(due)}';
    return DateFormat('MM-dd HH:mm').format(due);
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({
    required this.item,
    required this.onToggle,
    required this.onRun,
    required this.onDelete,
  });

  final ScheduleItem item;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRun;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          HubIcon(HubGlyph.clock, color: c.brand, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: () => context.push('/schedule'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      _triggerLabel(item),
                      if (item.nextRunLabel.isNotEmpty) item.nextRunLabel,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  ),
                ],
              ),
            ),
          ),
          Pressable(
            onTap: onRun,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Text(
                '跑一次',
                style: TextStyle(fontSize: 11, color: c.brand),
              ),
            ),
          ),
          Switch(
            value: item.enabled,
            onChanged: onToggle,
            activeThumbColor: c.onBrand,
            activeTrackColor: c.brand,
          ),
          Pressable(
            onTap: onDelete,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.delete_outline, size: 18, color: c.danger),
            ),
          ),
        ],
      ),
    );
  }

  String _triggerLabel(ScheduleItem item) {
    final raw = item.cron;
    if (raw.startsWith('cron:')) return '周期 ${raw.substring(5)}';
    if (raw.startsWith('interval:')) {
      final seconds = int.tryParse(raw.substring(9)) ?? 0;
      if (seconds >= 3600) return '每 ${seconds ~/ 3600} 小时';
      if (seconds >= 60) return '每 ${seconds ~/ 60} 分钟';
      return '每 $seconds 秒';
    }
    if (raw.startsWith('date:')) return '一次 ${raw.substring(5)}';
    return raw;
  }
}
