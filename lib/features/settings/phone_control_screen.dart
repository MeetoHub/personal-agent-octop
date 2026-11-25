import 'package:material_ui/material_ui.dart';

import '../../core/system/native_phone.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

class PhoneControlScreen extends StatefulWidget {
  const PhoneControlScreen({super.key});

  @override
  State<PhoneControlScreen> createState() => _PhoneControlScreenState();
}

class _PhoneControlScreenState extends State<PhoneControlScreen> {
  PhoneStatus? _status;
  ({String status, String detail})? _shell;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final status = await NativePhone.status();
    final shell = await NativePhone.shellStatus();
    if (!mounted) return;
    setState(() {
      _status = status;
      _shell = shell;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final s = _status;
    return SubPage(
      title: '手机能力',
      subtitle: '数据读取 / 无障碍前台 / 虚拟屏后台',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '配对与虚拟屏由 Mika 运行时执行；这里只控制本机权限与开关。',
      children: [
        if (_loading) const LoadingBlock(),
        if (!_loading && s != null) ...[
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusDot(
                      color: s.state == 'ready'
                          ? c.success
                          : s.state == 'failed'
                              ? c.danger
                              : c.warningText,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      switch (s.state) {
                        'ready' => '虚拟屏就绪',
                        'starting' => '正在启动虚拟屏',
                        'failed' => '虚拟屏不可用',
                        _ => '虚拟屏未启动',
                      },
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    if (s.state == 'ready')
                      PillButton(
                        text: '停止',
                        filled: false,
                        onTap: _busy ? null : _stop,
                      )
                    else
                      PillButton(
                        text: _busy ? '启动中…' : '启动',
                        filled: true,
                        onTap: _busy ? null : _start,
                      ),
                  ],
                ),
                if (s.stateDetail.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    s.stateDetail,
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  ),
                ],
                const SizedBox(height: 10),
                _Line('无障碍服务', s.accessibility),
                _Line('联系人', s.contacts),
                _Line('短信', s.sms),
                _Line('日历', s.calendar),
                _Line('定位', s.location),
                _Line('通知权限', s.notifications),
              ],
            ),
          ),
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusDot(
                      color: switch (_shell?.status) {
                        'running' => c.success,
                        'failed' => c.danger,
                        'connecting' => c.warningText,
                        _ => c.textTertiary,
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        switch (_shell?.status) {
                          'running' => '手机助手已连接',
                          'connecting' => '正在连接手机助手',
                          'wireless_off' => '无线调试关着',
                          'not_paired' => '还没配对无线调试',
                          'failed' => '手机助手需要处理',
                          _ => '手机助手状态未知',
                        },
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_shell?.detail.isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Text(
                    _shell!.detail,
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    PillButton(
                      text: '开始配对',
                      filled: true,
                      onTap: () async {
                        await NativePhone.beginPairing();
                        await _load();
                      },
                    ),
                    PillButton(
                      text: '重试',
                      filled: false,
                      onTap: () async {
                        await NativePhone.retryShell();
                        await _load();
                      },
                    ),
                    PillButton(
                      text: '解除配对',
                      filled: false,
                      onTap: () async {
                        await NativePhone.unpair();
                        await _load();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          OctopCard(
            child: Column(
              children: [
                _SwitchRow(
                  title: '允许 router 操控手机',
                  subtitle: '虚拟屏点击 / 滑动 / 打开 App',
                  value: s.allowRouter,
                  onChanged: (v) async {
                    await NativePhone.setAllowRouter(v);
                    await _load();
                  },
                ),
                Divider(height: 16, color: c.borderSecondary),
                _SwitchRow(
                  title: '允许前台无障碍操作',
                  subtitle: '在你当前屏幕上点按与输入',
                  value: s.allowForeground,
                  onChanged: (v) async {
                    await NativePhone.setAllowForeground(v);
                    await _load();
                  },
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillButton(
                text: '申请数据权限',
                filled: true,
                onTap: () async {
                  await NativePhone.requestDataPermissions();
                  await Future<void>.delayed(
                    const Duration(milliseconds: 800),
                  );
                  await _load();
                },
              ),
              PillButton(
                text: '无障碍设置',
                filled: false,
                onTap: NativePhone.openAccessibility,
              ),
              PillButton(
                text: '开发者选项',
                filled: false,
                onTap: NativePhone.openDeveloperSettings,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    await NativePhone.start();
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  Future<void> _stop() async {
    setState(() => _busy = true);
    await NativePhone.stop();
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.ok);

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
          const Spacer(),
          Text(
            ok ? '已授权' : '未授权',
            style: TextStyle(
              fontSize: 12,
              color: ok ? c.success : c.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: c.onBrand,
          activeTrackColor: c.brand,
        ),
      ],
    );
  }
}
