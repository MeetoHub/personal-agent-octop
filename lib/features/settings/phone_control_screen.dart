import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/system/native_overlay.dart';
import '../../core/system/native_phone.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import 'settings_common.dart';

/// 原生补充诊断通道：通知使用权、虚拟屏会话与首帧状态。
const _phoneExt = MethodChannel('octop/phone_ext');

Future<bool> _notificationAccessGranted() async {
  try {
    return await _phoneExt.invokeMethod<bool>('phoneExt.notificationAccess') ??
        false;
  } catch (_) {
    return false;
  }
}

Future<bool> _overlayGranted() async {
  try {
    return await NativeOverlay.granted();
  } catch (_) {
    return false;
  }
}

/// 手机能力总入口：一个页面分三层，按 router 实际需要开启。
///
/// 1. 数据读取：通讯录 / 短信 / 日历 / 通知 / 相册 / 位置，逐项系统授权。
/// 2. 前台操作：无障碍服务，router 可以在前台打开 App 并点击。
/// 3. 虚拟屏后台：必须先开无线调试并配对；开启只是授权 router 使用，
///    不会立刻建屏；router 真正调用时才出现实时小窗 / 桌面浮窗。
class PhoneControlScreen extends StatefulWidget {
  const PhoneControlScreen({super.key});

  @override
  State<PhoneControlScreen> createState() => _PhoneControlScreenState();
}

class _PhoneControlScreenState extends State<PhoneControlScreen> {
  PhoneStatus? _status;
  String _shell = 'unknown';
  String _shellDetail = '';
  bool _devOptions = false;
  bool _wirelessDebugging = false;
  bool _overlay = false;
  bool _notificationAccess = false;
  bool _busy = false;
  Timer? _timer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    // 从系统设置返回时页面不重建：隔一会儿重读一次。
    _timer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final statusFuture = NativePhone.status();
      final shellFuture = NativePhone.shellStatus();
      final flagsFuture = NativePhone.devFlags();
      final overlayFuture = _overlayGranted();
      final notifyFuture = _notificationAccessGranted();
      final status = await statusFuture;
      final shell = await shellFuture;
      final flags = await flagsFuture;
      final overlay = await overlayFuture;
      final notify = await notifyFuture;
      if (!mounted) return;
      setState(() {
        _status = status;
        _shell = shell.status;
        _shellDetail = shell.detail;
        _devOptions = flags.developerOptions;
        _wirelessDebugging = flags.wirelessDebugging;
        _overlay = overlay;
        _notificationAccess = notify;
      });
    } catch (_) {
      // 通道暂时不可用就保持上一次状态，下一轮再读。
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _requestDataPermissions() async {
    await NativePhone.requestDataPermissions();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await _refresh();
  }

  Future<void> _openNotificationAccess() => NativePhone.openNotificationAccess();

  Future<void> _openAccessibility() async {
    await NativePhone.openAccessibility();
  }

  Future<void> _openDeveloperOptions() async {
    await NativePhone.openDeveloperSettings();
    await _refresh();
  }

  Future<void> _startWirelessDebugging(PhoneStatus status) async {
    if (!status.accessibility) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('先开启无障碍服务，才能自动读取配对码')));
      await NativePhone.openAccessibility();
      return;
    }
    await NativePhone.beginPairing();
    await NativePhone.openWirelessDebugging();
    await _refresh();
  }

  Future<void> _retryShell() async {
    await NativePhone.retryShell();
    await _refresh();
  }

  Future<void> _openOverlaySettings() => NativeOverlay.openSettings();

  Future<void> _startScreen() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await NativePhone.start();
      if (!mounted) return;
      if (!ok) {
        final detail = _status?.stateDetail ?? '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detail.trim().isEmpty ? '启动失败，先检查上面的四项前提' : detail,
            ),
          ),
        );
      }
    } catch (_) {
      // 通道不可用时保持原状态，下一轮轮询会再读。
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refresh();
  }

  Future<void> _stopScreen() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await NativePhone.stop();
    } catch (_) {
      // 忽略：停止失败下一轮状态也会对齐。
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refresh();
  }

  Future<void> _setAllowForeground(bool value) async {
    await NativePhone.setAllowForeground(value);
    await _refresh();
  }

  Future<void> _setAllowRouter(bool value) async {
    await NativePhone.setAllowRouter(value);
    // 关掉能力时把正在跑的虚拟屏一起收掉，避免后台还留着一块屏。
    if (!value) await NativePhone.stop();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final perms = status == null ? const <_Perm>[] : _dataPerms(status);
    final wirelessReady = _shell == 'running';
    final missing = status == null
        ? const <String>[]
        : <String>[
            if (!status.accessibility) '无障碍服务',
            if (!wirelessReady) '无线调试',
            if (!_overlay) '悬浮窗权限',
            if (!_notificationAccess) '通知使用权',
          ];
    return SubPage(
      title: '手机能力',
      subtitle: '数据 / 无障碍 / 虚拟屏，按 router 需要开启',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _refresh,
      children: [
        if (status == null)
          const LoadingBlock()
        else ...[
          _OverviewCard(status: status, shell: _shell, perms: perms),
          const SectionHeader(title: '虚拟屏前提', trailing: '四项全开才能建屏'),
          _ReadinessCard(
            status: status,
            shell: _shell,
            shellDetail: _shellDetail,
            overlay: _overlay,
            notificationAccess: _notificationAccess,
            missing: missing,
            busy: _busy,
            onAccessibility: _openAccessibility,
            onWireless: () => _startWirelessDebugging(status),
            onOverlay: _openOverlaySettings,
            onNotification: _openNotificationAccess,
            onStart: _startScreen,
            onStop: _stopScreen,
          ),
          const SectionHeader(title: '第一层 · 数据读取', trailing: '逐项授权'),
          _DataCard(
            perms: perms,
            onRequest: _requestDataPermissions,
            onOpenNotificationAccess: _openNotificationAccess,
          ),
          const SectionHeader(title: '第二层 · 前台操作', trailing: '无障碍'),
          _AccessibilityCard(
            status: status,
            onOpenAccessibility: _openAccessibility,
            onAllowForeground: _setAllowForeground,
          ),
          const SectionHeader(title: '第三层 · 虚拟屏后台', trailing: '需要无线调试'),
          _ShellCard(
            status: status,
            shell: _shell,
            detail: _shellDetail,
            devOptions: _devOptions,
            wirelessDebugging: _wirelessDebugging,
            onDeveloperOptions: _openDeveloperOptions,
            onWirelessDebugging: () => _startWirelessDebugging(status),
            onRetry: _retryShell,
            onAllowRouter: _setAllowRouter,
          ),
        ],
      ],
    );
  }
}

class _Perm {
  const _Perm({
    required this.label,
    required this.desc,
    required this.granted,
    this.special = false,
  });

  final String label;
  final String desc;
  final bool granted;
  final bool special;
}

List<_Perm> _dataPerms(PhoneStatus status) => [
  _Perm(label: '通讯录', desc: '读联系人，供 router 查人', granted: status.contacts),
  _Perm(label: '短信', desc: '读收发记录；发送必须你确认', granted: status.sms),
  _Perm(label: '日历 / 闹钟', desc: '看日程，替你设提醒', granted: status.calendar),
  _Perm(
    label: '通知',
    desc: '读取最近通知，做摘要',
    granted: status.notifications,
    special: true,
  ),
  _Perm(label: '相册', desc: '读最近的图片', granted: status.photos),
  _Perm(label: '位置', desc: '读最后已知位置', granted: status.location),
];

String _shellColorKey(String shell) => switch (shell) {
  'running' => 'success',
  'not_paired' => 'muted',
  'failed' => 'danger',
  _ => 'warning',
};

String _shellTag(String shell) => switch (shell) {
  'running' => '已连接',
  'not_paired' => '未配对',
  'failed' => '需要处理',
  _ => '连接中',
};

String _failureText(String reason) => switch (reason) {
  'WrongCode' => '配对码不对或已过期',
  'PairingWindowClosed' => '配对窗口关掉了，重新打开再配对',
  'NoWifi' => '没有 Wi-Fi，无线调试连不上',
  'WifiNotAllowed' => '这个 Wi-Fi 没允许无线调试，请亲手打开一次',
  'ConnectFailed' => '连不上本机无线调试',
  'AuthorizationRevoked' => '授权被系统撤销了，重新配对',
  'KeyUnreadable' => '配对钥匙读不出来，重新配对',
  'HelperStartFailed' => '助手没能启动，点重试',
  'UsbHelperStopped' => 'USB 启动的助手停了',
  _ => '需要处理：$reason',
};

String _shellText(String shell, String detail) => switch (shell) {
  'not_paired' => '还没配对过无线调试',
  'wireless_off' => '配对过，但无线调试关着',
  'running' => '助手在运行，虚拟屏随时可建',
  'failed' => _failureText(detail),
  _ => '正在连接 / 启动助手',
};

String _guidance(bool devOptions, bool wirelessDebugging) {
  if (!devOptions) return '点「开发者选项」打开开发者选项，再打开无线调试。';
  if (!wirelessDebugging) {
    return '点「无线调试」→ 打开开关 → 点「使用配对码配对设备」，配对码一出现就会自动配对。';
  }
  return '无线调试已开。点「无线调试」→「使用配对码配对设备」，配对码一出现就会自动配对。';
}

// ────────────────────────── 概览 ──────────────────────────

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.status,
    required this.shell,
    required this.perms,
  });

  final PhoneStatus status;
  final String shell;
  final List<_Perm> perms;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final granted = perms.where((p) => p.granted).length;
    final total = perms.length;
    final running = shell == 'running';
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '三层能力',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _LayerRow(
            name: '数据读取',
            detail: '$granted/$total 项已授权',
            on: granted == total,
          ),
          const SizedBox(height: 8),
          _LayerRow(
            name: '前台操作',
            detail: status.accessibility ? '无障碍已开启' : '无障碍未开启',
            on: status.accessibility,
          ),
          const SizedBox(height: 8),
          _LayerRow(
            name: '虚拟屏后台',
            detail: !running
                ? '手机助手未连接'
                : status.allowRouter
                ? '已允许 router 使用'
                : '已连接，未允许 router',
            on: running && status.allowRouter,
          ),
        ],
      ),
    );
  }
}

class _LayerRow extends StatelessWidget {
  const _LayerRow({required this.name, required this.detail, required this.on});

  final String name;
  final String detail;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Row(
      children: [
        StatusDot(color: on ? c.success : c.textTertiary, size: 8),
        const SizedBox(width: 8),
        Text(name, style: TextStyle(fontSize: 13, color: c.textPrimary)),
        const Spacer(),
        Text(
          detail,
          style: TextStyle(
            fontSize: 11,
            color: on ? c.success : c.textTertiary,
          ),
        ),
      ],
    );
  }
}

// ────────────────────────── 虚拟屏前提检查 ──────────────────────────

/// 四项前提一眼看全：无障碍 / 无线调试 / 悬浮窗 / 通知使用权。
/// 每行都能跳到对应的系统页面；停止态直接写出缺哪几项。
class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard({
    required this.status,
    required this.shell,
    required this.shellDetail,
    required this.overlay,
    required this.notificationAccess,
    required this.missing,
    required this.busy,
    required this.onAccessibility,
    required this.onWireless,
    required this.onOverlay,
    required this.onNotification,
    required this.onStart,
    required this.onStop,
  });

  final PhoneStatus status;
  final String shell;
  final String shellDetail;
  final bool overlay;
  final bool notificationAccess;
  final List<String> missing;
  final bool busy;
  final VoidCallback onAccessibility;
  final VoidCallback onWireless;
  final VoidCallback onOverlay;
  final VoidCallback onNotification;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final running = status.state == 'ready';
    final starting = status.state == 'starting';
    final failed = status.state == 'failed';
    final allReady = missing.isEmpty;
    final headline = switch (status.state) {
      'ready' => '虚拟屏正在运行',
      'starting' => '正在启动虚拟屏',
      'failed' => '虚拟屏启动失败',
      _ => '虚拟屏还没启动',
    };
    final summary = switch (status.state) {
      'ready' => '对话页右下角小窗显示画面；切到后台会出现桌面胶囊。',
      'starting' => status.stateDetail.trim().isEmpty
          ? '正在连接手机助手、创建虚拟屏…'
          : '正在启动：${status.stateDetail}',
      'failed' => status.stateDetail.trim().isEmpty
          ? '检查下面四项后点「重试」。'
          : status.stateDetail,
      _ => allReady
          ? '四项前提都满足，可以在对话里让 agent 建屏，或点「启动测试」。'
          : '还缺：${missing.join('、')}',
    };
    final tone = running
        ? c.success
        : failed
        ? c.danger
        : starting
        ? c.warningText
        : c.textTertiary;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusDot(color: tone, size: 9),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  headline,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Tag(
                text: '${4 - missing.length}/4 就绪',
                color: allReady ? c.success : c.warningText,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            summary,
            style: TextStyle(
              fontSize: 11,
              height: 16 / 11,
              color: failed ? c.danger : c.textTertiary,
            ),
          ),
          const SizedBox(height: 12),
          _CheckRow(
            label: '无障碍服务',
            desc: '读屏、在虚拟屏里找控件；桌面胶囊也依赖它。',
            granted: status.accessibility,
            action: '去开启',
            onTap: onAccessibility,
          ),
          const SizedBox(height: 10),
          _CheckRow(
            label: '无线调试',
            desc: _shellText(shell, shellDetail),
            granted: shell == 'running',
            action: shell == 'not_paired' ? '去配对' : '去开启',
            onTap: onWireless,
          ),
          const SizedBox(height: 10),
          _CheckRow(
            label: '悬浮窗权限',
            desc: '系统里允许「显示在其他应用上层」。',
            granted: overlay,
            action: '去开启',
            onTap: onOverlay,
          ),
          const SizedBox(height: 10),
          _CheckRow(
            label: '通知使用权',
            desc: '读通知做摘要；在系统设置里勾选 Octop。',
            granted: notificationAccess,
            action: '去开启',
            onTap: onNotification,
          ),
          if (busy) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.brand,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '正在处理…',
                  style: TextStyle(fontSize: 11, color: c.textTertiary),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (!running && !starting)
                PillButton(
                  text: '启动测试',
                  filled: true,
                  onTap: busy ? null : onStart,
                ),
              if (running || starting)
                PillButton(
                  text: '停止虚拟屏',
                  filled: false,
                  onTap: busy ? null : onStop,
                ),
              const Spacer(),
              Text(
                '常驻服务随 App 启动',
                style: TextStyle(fontSize: 10, color: c.textTertiary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.desc,
    required this.granted,
    required this.action,
    required this.onTap,
  });

  final String label;
  final String desc;
  final bool granted;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            granted ? Icons.check_circle : Icons.circle_outlined,
            size: 16,
            color: granted ? c.success : c.textTertiary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 13, color: c.textPrimary),
                ),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 10,
                    height: 14 / 10,
                    color: c.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (granted)
            Tag(text: '已开启', color: c.success)
          else
            PillButton(text: action, filled: false, onTap: onTap),
        ],
      ),
    );
  }
}

// ────────────────────────── 第一层 · 数据读取 ──────────────────────────

class _DataCard extends StatelessWidget {
  const _DataCard({
    required this.perms,
    required this.onRequest,
    required this.onOpenNotificationAccess,
  });

  final List<_Perm> perms;
  final VoidCallback onRequest;
  final VoidCallback onOpenNotificationAccess;

  @override
  Widget build(BuildContext context) {
    final canRequest = perms.any((p) => !p.granted && !p.special);
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < perms.length; i++) ...[
            if (i > 0) const SizedBox(height: 11),
            _PermRow(
              perm: perms[i],
              onOpenNotificationAccess: onOpenNotificationAccess,
            ),
          ],
          if (canRequest) ...[
            const SizedBox(height: 13),
            PillButton(text: '申请数据权限', filled: true, onTap: onRequest),
          ],
        ],
      ),
    );
  }
}

class _PermRow extends StatelessWidget {
  const _PermRow({required this.perm, required this.onOpenNotificationAccess});

  final _Perm perm;
  final VoidCallback onOpenNotificationAccess;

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
                perm.label,
                style: TextStyle(fontSize: 13, color: c.textPrimary),
              ),
              Text(
                perm.desc,
                style: TextStyle(
                  fontSize: 10,
                  height: 14 / 10,
                  color: c.textTertiary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (perm.granted)
          Tag(text: '已授权', color: c.success)
        else if (perm.special)
          PillButton(
            text: '去开启',
            filled: false,
            onTap: onOpenNotificationAccess,
          )
        else
          Tag(text: '未授权', color: c.textTertiary),
      ],
    );
  }
}

// ────────────────────────── 第二层 · 前台操作 ──────────────────────────

class _AccessibilityCard extends StatelessWidget {
  const _AccessibilityCard({
    required this.status,
    required this.onOpenAccessibility,
    required this.onAllowForeground,
  });

  final PhoneStatus status;
  final VoidCallback onOpenAccessibility;
  final ValueChanged<bool> onAllowForeground;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final on = status.accessibility;
    return OctopCard(
      child: Column(
        children: [
          Row(
            children: [
              StatusDot(color: on ? c.success : c.warningText, size: 9),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      on ? '无障碍服务已开启' : '无障碍服务未开启',
                      style: TextStyle(
                        fontSize: 14,
                        color: on ? c.textPrimary : c.warningText,
                      ),
                    ),
                    Text(
                      'router 可以在前台打开 App、点击、输入。这一层不需要无线调试。',
                      style: TextStyle(
                        fontSize: 11,
                        height: 16 / 11,
                        color: c.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              PillButton(
                text: on ? '已开启' : '去开启',
                filled: false,
                onTap: onOpenAccessibility,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _CardDivider(),
          const SizedBox(height: 12),
          _SwitchRow(
            title: '允许 router 在前台操作',
            subtitle: '会在你正在用的屏幕上点击/输入；默认关闭。',
            value: status.allowForeground,
            onChanged: onAllowForeground,
          ),
        ],
      ),
    );
  }
}

// ────────────────────────── 第三层 · 虚拟屏后台 ──────────────────────────

class _ShellCard extends StatelessWidget {
  const _ShellCard({
    required this.status,
    required this.shell,
    required this.detail,
    required this.devOptions,
    required this.wirelessDebugging,
    required this.onDeveloperOptions,
    required this.onWirelessDebugging,
    required this.onRetry,
    required this.onAllowRouter,
  });

  final PhoneStatus status;
  final String shell;
  final String detail;
  final bool devOptions;
  final bool wirelessDebugging;
  final VoidCallback onDeveloperOptions;
  final VoidCallback onWirelessDebugging;
  final VoidCallback onRetry;
  final ValueChanged<bool> onAllowRouter;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final colorKey = _shellColorKey(shell);
    final color = switch (colorKey) {
      'success' => c.success,
      'danger' => c.danger,
      'warning' => c.warningText,
      _ => c.textTertiary,
    };
    return OctopCard(
      child: Column(
        children: [
          Row(
            children: [
              StatusDot(color: color, size: 9),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '手机助手',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      _shellText(shell, detail),
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              Tag(text: _shellTag(shell), color: color),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillButton(
                text: '开发者选项',
                filled: false,
                onTap: onDeveloperOptions,
              ),
              PillButton(
                text: '无线调试',
                filled: false,
                onTap: onWirelessDebugging,
              ),
              PillButton(text: '重试', filled: false, onTap: onRetry),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _guidance(devOptions, wirelessDebugging),
              style: TextStyle(
                fontSize: 11,
                height: 16 / 11,
                color: c.textTertiary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _CardDivider(),
          const SizedBox(height: 12),
          _SwitchRow(
            title: '允许 router 使用虚拟屏',
            subtitle: '只开启能力，不立即建屏；router 真正调用时才在对话页右下角 / 桌面浮窗出现画面。',
            value: status.allowRouter,
            onChanged: onAllowRouter,
          ),
        ],
      ),
    );
  }
}

// ────────────────────────── 共用行 ──────────────────────────

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      color: context.octop.borderPrimary.withValues(alpha: 0.5),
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
              Text(title, style: TextStyle(fontSize: 14, color: c.textPrimary)),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  height: 16 / 11,
                  color: c.textTertiary,
                ),
              ),
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}
