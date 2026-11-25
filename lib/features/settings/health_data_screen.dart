import 'package:material_ui/material_ui.dart';

import '../../core/system/native_health.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

class HealthDataScreen extends StatefulWidget {
  const HealthDataScreen({super.key});

  @override
  State<HealthDataScreen> createState() => _HealthDataScreenState();
}

class _HealthDataScreenState extends State<HealthDataScreen> {
  HealthStatus? _status;
  int? _steps;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final status = await NativeHealth.status();
    final steps = await NativeHealth.stepsToday();
    if (!mounted) return;
    setState(() {
      _status = status;
      _steps = steps;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final status = _status;
    return SubPage(
      title: '健康数据获取',
      subtitle: '训练档案读取哪些手机数据',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '步数和用机情况本机就能读；睡眠、心率、运动、体重需要 Health Connect 授权，并由手表/手环或健康 App 写入。',
      children: [
        if (_loading) const LoadingBlock(),
        if (!_loading && status != null) ...[
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Line(
                  label: 'Health Connect',
                  value: switch (status.availability) {
                    'available' => '可用',
                    'update_required' => '需要更新',
                    _ => '不可用',
                  },
                  color: status.available ? c.success : c.warningText,
                ),
                _Line(
                  label: '已授权',
                  value: '${status.granted} / ${status.total} 项',
                  color: status.granted >= status.total
                      ? c.success
                      : c.textSecondary,
                ),
                _Line(
                  label: '用机情况访问',
                  value: status.usageAccess ? '已开启' : '未开启',
                  color: status.usageAccess ? c.success : c.warningText,
                ),
                _Line(
                  label: '今日步数',
                  value: _steps == null ? '—' : '$_steps 步',
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (status.available)
                PillButton(
                  text: '授权健康数据',
                  filled: true,
                  onTap: () async {
                    await NativeHealth.requestPermissions();
                    await Future<void>.delayed(
                      const Duration(milliseconds: 600),
                    );
                    await _load();
                  },
                ),
              if (!status.usageAccess)
                PillButton(
                  text: '打开用机权限设置',
                  filled: false,
                  onTap: NativeHealth.openUsageSettings,
                ),
              PillButton(text: '重新读取', filled: false, onTap: _load),
            ],
          ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: color ?? c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
