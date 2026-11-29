import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/model/models.dart';
import '../../core/sync/sync_repository.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/agenda_controller.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expert_avatar.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  final Set<String> _busy = <String>{};

  Future<void> _run(String id, Future<void> Function() action) async {
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _create({
    required String name,
    required String prompt,
    required String trigger,
  }) async {
    final clean = prompt.trim();
    if (clean.isEmpty) return;
    final agentId = ref.read(workspaceProvider).activeAgentId;
    final res = await _api.createCron(agentId, {
      'name': name.trim().isEmpty ? '定时任务' : name.trim(),
      'trigger': trigger,
      'prompt': clean,
      'task_type': 'agent',
      'enabled': true,
    });
    if (!mounted) return;
    if (res.ok) {
      await ref.read(workspaceProvider.notifier).refresh();
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('新建失败，请稍后再试')));
    }
  }

  Future<void> _showCreate(BuildContext context) async {
    final draft = await showModalBottomSheet<_ScheduleDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (context) => const _NewScheduleSheet(),
    );
    if (draft == null) return;
    await _create(
      name: draft.name,
      prompt: draft.prompt,
      trigger: draft.trigger,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final workspace = ref.watch(workspaceProvider);
    final controller = ref.read(agendaProvider.notifier);
    final schedules = workspace.schedules;
    final enabled = schedules.where((e) => e.enabled).length;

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
                    child: OctopIcon(
                      'chevron-left',
                      size: 22,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          PageHeader(
            title: '定时',
            subtitle: schedules.isEmpty
                ? '到点自己跑，不用你催'
                : '启用中 $enabled 条 · 共 ${schedules.length} 条',
            trailing: PillButton(
              text: '新建',
              filled: true,
              onTap: () => _showCreate(context),
            ),
          ),
          const SizedBox(height: 12),
          if (schedules.isEmpty)
            const EmptyHint(text: '还没有定时任务。在网页端建一个，这里就能看和开关。')
          else ...[
            SectionHeader(title: '任务列表', trailing: '${schedules.length} 条'),
            const SizedBox(height: 12),
            for (var i = 0; i < schedules.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _ScheduleCard(
                key: ValueKey(schedules[i].id),
                item: schedules[i],
                owner: _ownerOf(schedules[i], workspace.experts),
                busy: _busy.contains(schedules[i].id),
                onToggle: () => _run(
                  schedules[i].id,
                  () => controller.setScheduleEnabled(
                    schedules[i],
                    !schedules[i].enabled,
                  ),
                ),
                onRunNow: () => _run(
                  schedules[i].id,
                  () => controller.runScheduleNow(schedules[i]),
                ),
                onDelete: () => _run(
                  schedules[i].id,
                  () => controller.deleteSchedule(schedules[i]),
                ),
              ),
            ],
          ],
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
}

class _ScheduleCard extends StatefulWidget {
  const _ScheduleCard({
    super.key,
    required this.item,
    required this.owner,
    required this.busy,
    required this.onToggle,
    required this.onRunNow,
    required this.onDelete,
  });

  final ScheduleItem item;
  final Expert? owner;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onRunNow;
  final VoidCallback onDelete;

  @override
  State<_ScheduleCard> createState() => _ScheduleCardState();
}

class _ScheduleCardState extends State<_ScheduleCard> {
  // 删除不可撤销，第一次点只把按钮换成「确认」，避免手滑把定时任务删了
  bool _confirmDelete = false;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final item = widget.item;
    final owner = widget.owner;
    final busy = widget.busy;

    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusDot(color: item.enabled ? c.success : c.textTertiary),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _humanSchedule(item.cron),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: item.enabled ? c.textPrimary : c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: item.enabled,
                onChanged: busy ? null : (_) => widget.onToggle(),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Tag(
                text: item.kind == ScheduleKind.once ? '一次' : '周期',
                color: item.enabled ? c.brand : c.textTertiary,
              ),
              if (item.nextRunLabel.trim().isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  item.nextRunLabel,
                  style: TextStyle(fontSize: 11, color: c.textTertiary),
                ),
              ],
            ],
          ),
          if (owner != null || item.createdAt > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                if (owner != null) ...[
                  ExpertAvatar(
                    iconUrl: owner.iconUrl,
                    iconName: owner.iconName,
                    accent: Color(owner.color),
                    slot: 16,
                    imageLoader: (url) => SyncRepository().imageBytes(url),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      owner.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: c.textSecondary),
                    ),
                  ),
                ],
                if (item.createdAt > 0) ...[
                  if (owner != null)
                    Text(
                      ' · ',
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  Text(
                    '建立于 ${_createdLabel(item.createdAt)}',
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
                ],
              ],
            ),
          ],
          if (item.taskPrompt.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              height: 1,
              color: c.borderPrimary,
            ),
            const SizedBox(height: 9),
            Text(
              item.taskPrompt,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 19 / 13,
                color: c.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 11),
          Row(
            children: [
              const Spacer(),
              if (_confirmDelete) ...[
                _TextAction(
                  text: '取消',
                  color: c.textSecondary,
                  enabled: !busy,
                  onTap: () => setState(() => _confirmDelete = false),
                ),
                const SizedBox(width: 14),
                _TextAction(
                  text: '确认删除',
                  color: c.danger,
                  enabled: !busy,
                  onTap: widget.onDelete,
                ),
              ] else ...[
                _TextAction(
                  text: busy ? '…' : '跑一次',
                  color: c.brand,
                  enabled: !busy,
                  onTap: widget.onRunNow,
                ),
                const SizedBox(width: 14),
                _TextAction(
                  text: '删除',
                  color: c.danger,
                  enabled: !busy,
                  onTap: () => setState(() => _confirmDelete = true),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({
    required this.text,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  final String text;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      enabled: enabled,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: enabled ? color : c.textTertiary,
          ),
        ),
      ),
    );
  }
}

// ── 新建定时的最简表单：要做的事 + 什么时候跑 ─────────────

class _ScheduleDraft {
  const _ScheduleDraft({
    required this.name,
    required this.prompt,
    required this.trigger,
  });

  final String name;
  final String prompt;
  final String trigger;
}

class _NewScheduleSheet extends StatefulWidget {
  const _NewScheduleSheet();

  @override
  State<_NewScheduleSheet> createState() => _NewScheduleSheetState();
}

class _NewScheduleSheetState extends State<_NewScheduleSheet> {
  final TextEditingController _prompt = TextEditingController();
  final TextEditingController _name = TextEditingController();
  int _mode = 0; // 0 每天 / 1 每隔几小时 / 2 只一次
  int _hour = 9;
  int _minute = 0;
  int _everyHours = 2;
  bool _promptMissing = false;

  @override
  void dispose() {
    _prompt.dispose();
    _name.dispose();
    super.dispose();
  }

  String _trigger() {
    if (_mode == 0) return 'cron:$_minute $_hour * * *';
    if (_mode == 1) return 'interval:${_everyHours * 3600}';
    final now = DateTime.now();
    final t = DateTime(
      now.year,
      now.month,
      now.day,
      _hour,
      _minute,
    ).add(const Duration(days: 1));
    return "date:${DateFormat("yyyy-MM-dd'T'HH:mm").format(t)}";
  }

  void _submit() {
    final prompt = _prompt.text.trim();
    if (prompt.isEmpty) {
      setState(() => _promptMissing = true);
      return;
    }
    Navigator.of(context).pop(
      _ScheduleDraft(
        name: _name.text.trim(),
        prompt: prompt,
        trigger: _trigger(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: c.bgElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '新建定时',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Pressable(
                    onTap: () => Navigator.of(context).pop(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      child: Text(
                        '关闭',
                        style: TextStyle(fontSize: 12, color: c.textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const _FieldLabel('它要做什么'),
              const SizedBox(height: 6),
              _SheetField(
                controller: _prompt,
                hint: '例如：读一遍今天的日程，把要准备的整理给我',
                maxLines: 3,
                onChanged: (v) {
                  setState(() {
                    if (v.trim().isNotEmpty) _promptMissing = false;
                  });
                },
              ),
              if (_promptMissing) ...[
                const SizedBox(height: 4),
                Text(
                  '先写一句它到点要做什么',
                  style: TextStyle(fontSize: 11, color: c.danger),
                ),
              ],
              const SizedBox(height: 12),
              const _FieldLabel('名字（可不填）'),
              const SizedBox(height: 6),
              _SheetField(controller: _name, hint: '晨间简报'),
              const SizedBox(height: 14),
              const _FieldLabel('什么时候跑'),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _ModeChip(
                      label: const ['每天', '每隔几小时', '只一次'][i],
                      selected: _mode == i,
                      onTap: () => setState(() => _mode = i),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_mode == 1)
                    _Stepper(
                      value: '$_everyHours 小时',
                      onMinus: () {
                        if (_everyHours > 1) {
                          setState(() => _everyHours--);
                        }
                      },
                      onPlus: () {
                        if (_everyHours < 24) {
                          setState(() => _everyHours++);
                        }
                      },
                    )
                  else ...[
                    _Stepper(
                      value: _two(_hour),
                      onMinus: () => setState(() => _hour = (_hour + 23) % 24),
                      onPlus: () => setState(() => _hour = (_hour + 1) % 24),
                    ),
                    Text(
                      ' : ',
                      style: TextStyle(fontSize: 15, color: c.textTertiary),
                    ),
                    _Stepper(
                      value: _two(_minute),
                      onMinus: () =>
                          setState(() => _minute = (_minute + 55) % 60),
                      onPlus: () =>
                          setState(() => _minute = (_minute + 5) % 60),
                    ),
                    if (_mode == 2) ...[
                      const SizedBox(width: 8),
                      Text(
                        '明天',
                        style: TextStyle(fontSize: 11, color: c.textTertiary),
                      ),
                    ],
                  ],
                  const Spacer(),
                  PillButton(
                    text: '创建',
                    filled: _prompt.text.trim().isNotEmpty,
                    onTap: _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontSize: 11, color: context.octop.textTertiary),
    );
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.surfaceSunken,
        borderRadius: BorderRadius.circular(14),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        onChanged: onChanged,
        style: TextStyle(fontSize: 13, color: c.textPrimary),
        cursorColor: c.brand,
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: TextStyle(fontSize: 13, color: c.textTertiary),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.brand.withValues(alpha: 0.14) : c.surfaceSunken,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
            color: selected ? c.brand : c.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepperKey(label: '−', onTap: onMinus),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: c.textPrimary,
            ),
          ),
        ),
        _StepperKey(label: '+', onTap: onPlus),
      ],
    );
  }
}

class _StepperKey extends StatelessWidget {
  const _StepperKey({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: c.surfaceSunken,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(fontSize: 15, color: c.textSecondary),
          ),
        ),
      ),
    );
  }
}

// ── trigger → 人话 ─────────────────────────────────────

String _humanSchedule(String trigger) {
  if (trigger.trim().isEmpty) return '未设置';
  if (trigger.startsWith('interval:')) {
    final sec = int.tryParse(trigger.substring(9).trim());
    if (sec == null) return trigger;
    if (sec >= 86400 && sec % 86400 == 0) return '每 ${sec ~/ 86400} 天';
    if (sec >= 3600 && sec % 3600 == 0) return '每 ${sec ~/ 3600} 小时';
    if (sec >= 60 && sec % 60 == 0) return '每 ${sec ~/ 60} 分钟';
    return '每 $sec 秒';
  }
  if (trigger.startsWith('date:')) {
    final raw = trigger.substring(5).trim();
    final d = raw.length >= 16
        ? raw.substring(0, 16).replaceFirst('T', ' ')
        : raw;
    return '一次 · $d';
  }
  final expr = trigger.startsWith('cron:')
      ? trigger.substring(5).trim()
      : trigger;
  final f = expr.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (f.length < 5) return expr;
  final mi = f[0];
  final ho = f[1];
  final dom = f[2];
  final dow = f[4];
  String time() {
    final h = int.tryParse(ho) ?? 0;
    final m = int.tryParse(mi) ?? 0;
    return '${_two(h)}:${_two(m)}';
  }

  if (expr == '* * * * *') return '每分钟';
  if (mi.startsWith('*/') && ho == '*') return '每 ${mi.substring(2)} 分钟';
  if (ho == '*' && mi != '*') return '每小时第 $mi 分';
  if (ho != '*' && mi != '*' && dow == '1-5') return '工作日 ${time()}';
  if (ho != '*' && mi != '*' && dow != '*' && dow != '?') {
    return '每${_dowName(dow)} ${time()}';
  }
  if (ho != '*' && mi != '*' && dom != '*' && dom != '?') {
    return '每月 $dom 日 ${time()}';
  }
  if (ho != '*' && mi != '*') return '每天 ${time()}';
  return expr;
}

String _dowName(String s) {
  if (s == '0' || s == '7') return '周日';
  if (s == '1') return '周一';
  if (s == '2') return '周二';
  if (s == '3') return '周三';
  if (s == '4') return '周四';
  if (s == '5') return '周五';
  if (s == '6') return '周六';
  return '周$s';
}

String _two(int value) => value.toString().padLeft(2, '0');

String _createdLabel(int millis) {
  if (millis <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(
    millis > 1000000000000 ? millis : millis * 1000,
  );
  return '${_two(dt.month)}-${_two(dt.day)} '
      '${_two(dt.hour)}:${_two(dt.minute)}';
}
