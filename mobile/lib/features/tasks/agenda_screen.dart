import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/model/models.dart';
import '../../core/sync/sync_repository.dart';
import '../../core/system/native_weather.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/agenda_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expert_avatar.dart';
import '../../widgets/glass.dart';

class AgendaScreen extends ConsumerStatefulWidget {
  const AgendaScreen({super.key});

  @override
  ConsumerState<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends ConsumerState<AgendaScreen>
    with WidgetsBindingObserver {
  WeatherNow? _weather;
  bool _weatherLoading = true;
  bool _weatherDenied = false;
  final TextEditingController _newTitle = TextEditingController();
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadWeather();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _newTitle.dispose();
    super.dispose();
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadWeather();
  }

  Future<void> _loadWeather() async {
    try {
      final snap = await NativeWeather.now();
      if (!mounted) return;
      setState(() {
        _weather = snap.now;
        _weatherDenied = !snap.granted;
        _weatherLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _weatherLoading = false);
    }
  }

  Future<void> _grantLocation() async {
    setState(() => _weatherLoading = true);
    bool ok = false;
    try {
      ok = await NativeWeather.request();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      await _loadWeather();
    } else {
      setState(() {
        _weatherDenied = true;
        _weatherLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final agenda = ref.watch(agendaProvider);
    final workspace = ref.watch(workspaceProvider);
    final controller = ref.read(agendaProvider.notifier);
    final experts = workspace.experts;

    final open = agenda.items.where((e) => !e.done).toList(growable: false)
      ..sort((a, b) => (a.dueAt > 0 ? a.dueAt : 1 << 62)
          .compareTo(b.dueAt > 0 ? b.dueAt : 1 << 62));
    final done = agenda.items.where((e) => e.done).toList(growable: false);
    final today = open
        .where((e) => e.dueAt > 0 && _isTodayOrPast(e.dueAt))
        .toList(growable: false);
    final later = open
        .where((e) => e.dueAt > 0 && !_isTodayOrPast(e.dueAt))
        .toList(growable: false);
    final undated =
        open.where((e) => e.dueAt <= 0).toList(growable: false);

    return RefreshIndicator(
      onRefresh: controller.load,
      color: c.brand,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          18,
          MediaQuery.paddingOf(context).top + 18,
          18,
          30,
        ),
        children: [
          _AgendaHeader(
            weather: _weather,
            loading: _weatherLoading,
            denied: _weatherDenied,
            onGrant: _grantLocation,
          ),
          const SizedBox(height: 12),
          _QuickAdd(controller: _newTitle, adding: _adding, onAdd: _add),
          const SizedBox(height: 14),
          _SectionTitle(
            '日程',
            open.isEmpty ? null : '${open.length} 条没做',
          ),
          if (agenda.loading && agenda.items.isEmpty)
            const _HintCard(text: '正在取日程…')
          else if (agenda.error != null && agenda.items.isEmpty)
            _HintCard(
              text: '没连上日程接口。本体升级后这里会有内容（日程由管家添加）。',
              action: '重试',
              onAction: controller.load,
            )
          else if (open.isEmpty)
            const _HintCard(
              text: '还没有日程。跟我说「周五交物业费」这类事，我会记在这里。',
            ),
          if (today.isNotEmpty)
            _AgendaGroup(
              label: '今天',
              items: today,
              experts: experts,
              onToggle: controller.toggle,
            ),
          if (later.isNotEmpty)
            _AgendaGroup(
              label: '之后',
              items: later,
              experts: experts,
              onToggle: controller.toggle,
            ),
          if (undated.isNotEmpty)
            _AgendaGroup(
              label: '没定时间',
              items: undated,
              experts: experts,
              onToggle: controller.toggle,
            ),
          if (done.isNotEmpty) ...[
            const SizedBox(height: 4),
            Pressable(
              onTap: () => controller.setShowDone(!agenda.showDone),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Text(
                      '已完成 ${done.length}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      agenda.showDone
                          ? Icons.chevron_left
                          : Icons.chevron_right,
                      size: 18,
                      color: c.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
            if (agenda.showDone)
              _AgendaGroup(
                label: '',
                items: done,
                experts: experts,
                onToggle: controller.toggle,
              ),
          ],
          const SizedBox(height: 10),
          _SectionTitle(
            '定时任务',
            workspace.schedules.isEmpty
                ? null
                : '${workspace.schedules.where((e) => e.enabled).length} 个启用',
            trailing: workspace.schedules.isEmpty
                ? null
                : Pressable(
                    onTap: () => context.push('/schedule'),
                    child: Text(
                      '全部 ›',
                      style: TextStyle(
                        fontSize: 12,
                        color: c.textTertiary,
                      ),
                    ),
                  ),
          ),
          if (workspace.schedules.isEmpty)
            _ScheduleEmptyCard(onOpen: () => context.push('/schedule'))
          else
            Glass(
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < workspace.schedules.length; i++) ...[
                      if (i > 0) const _RowDivider(),
                      _ScheduleRow(
                        item: workspace.schedules[i],
                        owner: _ownerOf(workspace.schedules[i], experts),
                        onToggle: (v) => controller.setScheduleEnabled(
                          workspace.schedules[i],
                          v,
                        ),
                        onRun: () =>
                            controller.runScheduleNow(workspace.schedules[i]),
                        onOpen: () => context.push('/schedule'),
                        onDelete: () =>
                            controller.deleteSchedule(workspace.schedules[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 2),
            child: Text(
              '长任务不在这里：它们是对话里的一件活，去对话页左上角「活」里看。',
              style: TextStyle(
                fontSize: 11,
                height: 16 / 11,
                color: c.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Expert? _ownerOf(ScheduleItem item, List<Expert> experts) {
    if (item.agentId.isNotEmpty) {
      for (final e in experts) {
        if (e.id == item.agentId) return e;
      }
    }
    for (final e in experts) {
      if (e.isRootAgent) return e;
    }
    return experts.isEmpty ? null : experts.first;
  }

  bool _isTodayOrPast(int dueAt) {
    if (dueAt <= 0) return false;
    final due = DateTime.fromMillisecondsSinceEpoch(dueAt);
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
    return !due.isAfter(end);
  }
}

class _AgendaHeader extends StatelessWidget {
  const _AgendaHeader({
    required this.weather,
    required this.loading,
    required this.denied,
    required this.onGrant,
  });

  final WeatherNow? weather;
  final bool loading;
  final bool denied;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final place = weather?.place.trim() ?? '';
    final label = place.isEmpty ? _todayLabel() : '${_todayLabel()} · $place';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '任务',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
            ],
          ),
        ),
        _WeatherChip(
          weather: weather,
          loading: loading,
          denied: denied,
          onGrant: onGrant,
        ),
      ],
    );
  }

  String _todayLabel() {
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    final now = DateTime.now();
    return '${now.month}月${now.day}日 星期${weekdays[now.weekday - 1]}';
  }
}

class _WeatherChip extends StatelessWidget {
  const _WeatherChip({
    required this.weather,
    required this.loading,
    required this.denied,
    required this.onGrant,
  });

  final WeatherNow? weather;
  final bool loading;
  final bool denied;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final shape = BorderRadius.circular(18);
    return Pressable(
      onTap: denied ? onGrant : null,
      scaleDown: 0.95,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: c.bgElevated.withValues(alpha: 0.62),
          borderRadius: shape,
        ),
        child: denied
            ? Text(
                '开启定位',
                style: TextStyle(fontSize: 12, color: c.brand),
              )
            : loading && weather == null
                ? Text(
                    '定位中…',
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  )
                : weather == null
                    ? Text(
                        '无天气',
                        style: TextStyle(
                          fontSize: 11,
                          color: c.textTertiary,
                        ),
                      )
                    : Row(
                        children: [
                          Text(
                            weather!.emoji,
                            style: const TextStyle(fontSize: 18),
                          ),
                          const SizedBox(width: 6),
                          Column(
                            children: [
                              Text(
                                '${weather!.tempC}°',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                  color: c.textPrimary,
                                ),
                              ),
                              Text(
                                _subLine(weather!),
                                style: TextStyle(
                                  fontSize: 9,
                                  color: c.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
      ),
    );
  }

  String _subLine(WeatherNow w) {
    final hi = w.highC;
    final lo = w.lowC;
    if (hi == null || lo == null) return w.text;
    return '${w.text} · $hi°/$lo°';
  }
}

class _QuickAdd extends StatelessWidget {
  const _QuickAdd({
    required this.controller,
    required this.adding,
    required this.onAdd,
  });

  final TextEditingController controller;
  final bool adding;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Glass(
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => onAdd(),
                style: TextStyle(fontSize: 14, color: c.textPrimary),
                cursorColor: c.brand,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '加一件要办的事…',
                  hintStyle: TextStyle(fontSize: 14, color: c.textTertiary),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            Pressable(
              onTap: adding ? null : onAdd,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.brand,
                  shape: BoxShape.circle,
                ),
                child: adding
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
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(
    this.title,
    this.note, {
    this.trailing,
  });

  final String title;
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final row = Padding(
      padding: const EdgeInsets.only(left: 2, top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const Spacer(),
          if (note != null)
            Text(
              note!,
              style: TextStyle(fontSize: 12, color: c.textTertiary),
            ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
    return row;
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 19 / 13,
                color: c.textSecondary,
              ),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 10),
            Pressable(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  action!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: c.brand,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AgendaGroup extends StatelessWidget {
  const _AgendaGroup({
    required this.label,
    required this.items,
    required this.experts,
    required this.onToggle,
  });

  final String label;
  final List<AgendaItem> items;
  final List<Expert> experts;
  final ValueChanged<AgendaItem> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.textTertiary,
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        Glass(
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const _RowDivider(),
                  _AgendaRow(
                    item: items[i],
                    experts: experts,
                    onToggle: () => onToggle(items[i]),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      height: 1,
      color: c.borderSecondary.withValues(alpha: 0.5),
    );
  }
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({
    required this.item,
    required this.experts,
    required this.onToggle,
  });

  final AgendaItem item;
  final List<Expert> experts;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final overdue = !item.done &&
        item.dueAt > 0 &&
        item.dueAt < DateTime.now().millisecondsSinceEpoch;
    final meta = <String>[
      if (_dueLabel(item.dueAt) != null) _dueLabel(item.dueAt)!,
      if (item.remindAt > 0 && _dueLabel(item.remindAt) != null)
        '提醒 ${_dueLabel(item.remindAt)}',
      if (_assigneeLabel(item.assignedBy) != null)
        _assigneeLabel(item.assignedBy)!,
    ];
    return Pressable(
      onTap: onToggle,
      scaleDown: 0.99,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: item.done ? c.brand : Colors.transparent,
                border: Border.all(
                  color: item.done ? c.brand : c.borderSecondary,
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: item.done ? c.textTertiary : c.textPrimary,
                      decoration:
                          item.done ? TextDecoration.lineThrough : null,
                      decorationColor: c.textTertiary,
                    ),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (overdue) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '已过期',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: c.danger,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            meta.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: overdue ? c.danger : c.textTertiary,
                            ),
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

  String? _assigneeLabel(String assignedBy) {
    if (assignedBy.isEmpty || assignedBy == 'user') return null;
    if (assignedBy == 'assistant') return '管家安排';
    for (final e in experts) {
      if (e.id == assignedBy) return '${e.name} 安排';
    }
    return '管家安排';
  }

  String? _dueLabel(int dueAt) {
    if (dueAt <= 0) return null;
    final due = DateTime.fromMillisecondsSinceEpoch(dueAt);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(due.year, due.month, due.day);
    final diff = day.difference(today).inDays;
    final hm = DateFormat('HH:mm').format(due);
    return switch (diff) {
      0 => '今天 $hm',
      1 => '明天 $hm',
      -1 => '昨天 $hm',
      _ when due.year == now.year =>
        '${due.month}月${due.day}日 $hm',
      _ => '${due.year}年${due.month}月${due.day}日',
    };
  }
}

class _ScheduleEmptyCard extends StatelessWidget {
  const _ScheduleEmptyCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '还没有定时任务',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '到点自己跑的事：早报、提醒、巡检。',
                  style: TextStyle(fontSize: 12, color: c.textTertiary),
                ),
              ],
            ),
          ),
          Pressable(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                '新建',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: c.brand,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({
    required this.item,
    required this.owner,
    required this.onToggle,
    required this.onRun,
    required this.onOpen,
    required this.onDelete,
  });

  final ScheduleItem item;
  final Expert? owner;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRun;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.startToEnd,
      confirmDismiss: (_) async {
        final ok = await _confirmDelete(context);
        if (!ok) return false;
        onDelete();
        return false;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        decoration: BoxDecoration(
          color: const Color(0xFFE0443E),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline, size: 16, color: Colors.white),
            const SizedBox(width: 5),
            const Text(
              '删除',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      child: Pressable(
        onTap: onOpen,
        scaleDown: 0.99,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: item.enabled
                            ? c.textPrimary
                            : c.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _triggerLine(item),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        if (owner != null) ...[
                          ExpertAvatar(
                            iconUrl: owner!.iconUrl,
                            iconName: owner!.iconName,
                            accent: Color(owner!.color),
                            slot: 16,
                            imageLoader: (url) =>
                                SyncRepository().imageBytes(url),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              owner!.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                        if (item.createdAt > 0) ...[
                          if (owner != null)
                            Text(
                              ' · ',
                              style: TextStyle(
                                fontSize: 10,
                                color: c.textTertiary,
                              ),
                            ),
                          Text(
                            '建立于 ${_createdLabel(item.createdAt)}',
                            style: TextStyle(
                              fontSize: 10,
                              color: c.textTertiary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: onRun,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Text(
                    '跑一次',
                    style: TextStyle(fontSize: 11, color: c.brand),
                  ),
                ),
              ),
              Switch(value: item.enabled, onChanged: onToggle),
              Pressable(
                onTap: () => _handleDelete(context),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: c.danger,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleDelete(BuildContext context) async {
    if (await _confirmDelete(context)) onDelete();
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final c = context.octop;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgElevated,
        title: Text('删除定时任务', style: TextStyle(color: c.textPrimary)),
        content: Text(
          '「${item.name}」会停止自动运行，删除后不能恢复。',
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
    return ok == true;
  }

  String _createdLabel(int millis) {
    if (millis <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(
      millis > 1000000000000 ? millis : millis * 1000,
    );
    return DateFormat('MM-dd HH:mm').format(dt);
  }

  String _triggerLine(ScheduleItem item) {
    final next = item.nextRunLabel.trim();
    return next.isEmpty ? _triggerLabel(item) : '${_triggerLabel(item)} · $next';
  }

  String _triggerLabel(ScheduleItem item) {
    final raw = item.cron;
    if (item.kind == ScheduleKind.once) return '只跑一次';
    if (!raw.startsWith('cron:') && !raw.startsWith('interval:')) return raw;
    if (raw.startsWith('interval:')) {
      return '每 ${raw.substring(9).trim()}';
    }
    final expr = raw
        .substring(5)
        .trim()
        .split(' ')
        .where((e) => e.isNotEmpty)
        .toList();
    if (expr.length >= 2) {
      if (expr[0] == '*' && expr[1].startsWith('*/')) {
        return '每 ${expr[1].substring(2)} 分钟';
      }
      if (expr[1] == '*' && int.tryParse(expr[0]) != null) {
        return '每小时第 ${expr[0]} 分钟';
      }
      final minute = int.tryParse(expr[0]);
      final hour = int.tryParse(expr[1]);
      if (minute != null && hour != null) {
        return '每天 ${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      }
    }
    return raw;
  }
}
