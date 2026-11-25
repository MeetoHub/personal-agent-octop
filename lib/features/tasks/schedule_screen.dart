import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/model/models.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/agenda_controller.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/hub_icons.dart';
import '../settings/settings_common.dart';

class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  bool _creating = false;

  Future<void> _create({
    required String name,
    required String prompt,
    required String trigger,
  }) async {
    if (prompt.trim().isEmpty) return;
    setState(() => _creating = true);
    final agentId = ref.read(workspaceProvider).activeAgentId;
    final res = await _api.createCron(agentId, {
      'name': name.trim().isEmpty ? '定时任务' : name.trim(),
      'trigger': trigger,
      'prompt': prompt.trim(),
      'task_type': 'agent',
      'enabled': true,
    });
    if (!mounted) return;
    setState(() => _creating = false);
    if (res.ok) {
      await ref.read(workspaceProvider.notifier).refresh();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('新建失败，请稍后再试')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final workspace = ref.watch(workspaceProvider);
    final controller = ref.read(agendaProvider.notifier);
    return SubPage(
      title: '定时任务',
      subtitle: '到点它自己跑，不用你盯着',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: () => ref.read(workspaceProvider.notifier).refresh(),
      note: '定时任务挂在当前 agent 上；删除后不能恢复。',
      children: [
        if (workspace.schedules.isEmpty)
          const EmptyHint(text: '还没有定时任务。')
        else
          for (final item in workspace.schedules)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OctopCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        HubIcon(HubGlyph.clock, color: c.brand, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                        Switch(
                          value: item.enabled,
                          onChanged: (v) => controller.setScheduleEnabled(
                            item,
                            v,
                          ),
                          activeThumbColor: c.onBrand,
                          activeTrackColor: c.brand,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [
                        _triggerLabel(item),
                        if (item.nextRunLabel.isNotEmpty) item.nextRunLabel,
                      ].join(' · '),
                      style: TextStyle(fontSize: 12, color: c.textTertiary),
                    ),
                    if (item.taskPrompt.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        item.taskPrompt,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 18 / 12,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        PillButton(
                          text: '跑一次',
                          filled: false,
                          onTap: () => controller.runScheduleNow(item),
                        ),
                        const Spacer(),
                        PillButton(
                          text: '删除',
                          filled: false,
                          onTap: () => _confirmDelete(context, item),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 8),
        PillButton(
          text: _creating ? '新建中…' : '新建定时任务',
          filled: true,
          onTap: _creating ? null : () => _showCreate(context),
        ),
      ],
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

  Future<void> _confirmDelete(BuildContext context, ScheduleItem item) async {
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
    if (ok == true) {
      await ref.read(agendaProvider.notifier).deleteSchedule(item);
    }
  }

  Future<void> _showCreate(BuildContext context) async {
    final c = context.octop;
    final name = TextEditingController();
    final prompt = TextEditingController();
    final time = TextEditingController(text: '09:00');
    final interval = TextEditingController(text: '60');
    var kind = 'daily';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.bgElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              18,
              20,
              MediaQuery.viewInsetsOf(context).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '新建定时任务',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                _SheetField(
                  controller: name,
                  hint: '名称（可空）',
                ),
                const SizedBox(height: 10),
                _SheetField(
                  controller: prompt,
                  hint: '到点要它做什么',
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    _KindChip(
                      label: '每天',
                      selected: kind == 'daily',
                      onTap: () => setSheet(() => kind = 'daily'),
                    ),
                    _KindChip(
                      label: '间隔',
                      selected: kind == 'interval',
                      onTap: () => setSheet(() => kind = 'interval'),
                    ),
                    _KindChip(
                      label: '一次',
                      selected: kind == 'once',
                      onTap: () => setSheet(() => kind = 'once'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (kind == 'daily')
                  _SheetField(
                    controller: time,
                    hint: 'HH:mm，如 09:00',
                  )
                else if (kind == 'interval')
                  _SheetField(
                    controller: interval,
                    hint: '间隔分钟数',
                    keyboardType: TextInputType.number,
                  )
                else
                  _SheetField(
                    controller: time,
                    hint: 'yyyy-MM-dd HH:mm',
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: PillButton(
                    text: '创建',
                    filled: true,
                    onTap: () {
                      final trigger = _buildTrigger(
                        kind,
                        time.text,
                        interval.text,
                      );
                      if (trigger == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('时间格式不对')),
                        );
                        return;
                      }
                      Navigator.pop(context);
                      _create(
                        name: name.text,
                        prompt: prompt.text,
                        trigger: trigger,
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    name.dispose();
    prompt.dispose();
    time.dispose();
    interval.dispose();
  }

  String? _buildTrigger(String kind, String time, String interval) {
    if (kind == 'daily') {
      final parts = time.trim().split(':');
      final h = int.tryParse(parts.first);
      final m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
      if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
        return null;
      }
      return 'cron:${m.toString().padLeft(2, '0')} ${h.toString().padLeft(2, '0')} * * *';
    }
    if (kind == 'interval') {
      final minutes = int.tryParse(interval.trim());
      if (minutes == null || minutes <= 0) return null;
      return 'interval:${minutes * 60}';
    }
    try {
      final date = DateFormat('yyyy-MM-dd HH:mm').parseStrict(time.trim());
      return 'date:${DateFormat("yyyy-MM-dd'T'HH:mm").format(date)}';
    } catch (_) {
      return null;
    }
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: c.surfaceSunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.borderInput),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        style: TextStyle(fontSize: 14, color: c.textPrimary),
        cursorColor: c.brand,
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: TextStyle(fontSize: 14, color: c.textTertiary),
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? c.brand.withValues(alpha: 0.14)
              : c.surfaceSunken,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? c.brand : c.borderInput,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: selected ? c.brand : c.textSecondary,
          ),
        ),
      ),
    );
  }
}
