import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/health/health_sync.dart';
import '../../core/system/native_health.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

/// Health Connect 的读取权限是固定的 android.permission.health.*
const _stepsPermission = 'android.permission.health.READ_STEPS';
const _sleepPermission = 'android.permission.health.READ_SLEEP';
const _heartPermission = 'android.permission.health.READ_HEART_RATE';
const _exercisePermission = 'android.permission.health.READ_EXERCISE';
const _weightPermission = 'android.permission.health.READ_WEIGHT';

const _appleGuideUrl =
    'https://support.apple.com/zh-cn/guide/iphone/iph1fbef4daa/ios';

/// 健康数据获取：授权入口 + 采集项状态 + 手表说明 + 试读。
///
/// 数据源只有两个：用机情况（UsageStatsManager，特殊访问权限）和
/// 健康数据（Health Connect，手表/手环厂商 App 往里同步，我们只读）。
/// 这页不保存开关——能力是否可用完全由系统授权状态决定，避免“App 里开了、系统没授权”的假象。
class HealthDataScreen extends StatefulWidget {
  const HealthDataScreen({super.key});

  @override
  State<HealthDataScreen> createState() => _HealthDataScreenState();
}

class _HealthDataScreenState extends State<HealthDataScreen> {
  static const _channel = MethodChannel('octop/native');

  HealthStatus? _status;
  Set<String> _granted = const {};
  bool _activityOk = false;
  List<HealthStepSource>? _stepSources;
  bool _sourcesLoading = false;
  String? _sourcesError;
  bool _loading = true;
  bool _refreshing = false;
  bool _testing = false;
  String _testResult = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    // 从系统设置页返回时页面不重建，隔一会儿重读一次。
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final status = await NativeHealth.status();
      final granted = await NativeHealth.granted();
      final activity = await NativeHealth.activityGranted();
      if (!mounted) return;
      setState(() {
        _status = status;
        _granted = granted.toSet();
        _activityOk = activity;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _authorizeHealth() async {
    final status = _status;
    if (status == null || !status.available) {
      await NativeHealth.installHealthConnect();
      return;
    }
    try {
      await NativeHealth.requestPermissions();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await _refresh();
    } on PlatformException catch (e) {
      if (!mounted) return;
      final message = e.code == 'health_unavailable'
          ? 'Health Connect 不可用，先安装或更新'
          : '没能打开授权页（${e.message ?? e.code}），已打开系统权限页';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      await NativeHealth.openSettings();
    }
  }

  Future<void> _openUsageSettings() => NativeHealth.openUsageSettings();

  Future<void> _openSystemSettings() => NativeHealth.openSettings();

  Future<void> _requestActivity() async {
    final ok = await NativeHealth.requestActivity();
    if (!mounted) return;
    setState(() => _activityOk = ok);
    await _refresh();
  }

  Future<void> _loadStepSources() async {
    if (_sourcesLoading) return;
    setState(() {
      _sourcesLoading = true;
      _sourcesError = null;
    });
    try {
      final list = await NativeHealth.stepSources(days: 90);
      if (!mounted) return;
      setState(() {
        _stepSources = list;
        _sourcesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sourcesLoading = false;
        _sourcesError = '$e';
      });
    }
  }

  Future<void> _test() async {
    if (_testing) return;
    setState(() => _testing = true);
    final result = await _readOnce();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = result;
    });
  }

  /// 走的是和助手完全相同的读取路径，逐项拼出报告。
  Future<String> _readOnce() async {
    final health = await _dailyRoot('health.daily');
    final usage = await _dailyRoot('usage.daily');
    final healthData = health?['data'];
    final h = _firstDay(health);
    final u = _firstDay(usage);
    final lines = <String>[];

    if (h == null) {
      lines.add('健康数据：${_errorOf(health)}');
    } else {
      lines.add('日期：${h['date'] ?? ''}');
      final steps = h['steps'];
      lines.add('步数：${steps ?? '—'}（${h['steps_source'] ?? '未授权'}）');
      lines.add('睡眠：${_minutes(h['sleep_minutes'])}');
      final heart = h['heart_rate'];
      lines.add(
        '心率：${heart is Map ? '均 ${heart['avg']} / 低 ${heart['min']} / 高 ${heart['max']}' : '—'}',
      );
      lines.add('运动：${_workoutNames(h['workouts'])}');
      final hcStatus = healthData is Map
          ? '${healthData['health_connect'] ?? ''}'
          : '';
      if (hcStatus != 'available') lines.add('Health Connect：$hcStatus');
    }

    lines.add('');
    if (u == null) {
      lines.add('用机情况：${_errorOf(usage)}');
    } else {
      lines.add('亮屏：${_minutes(u['screen_on_minutes'])}');
      lines.add('解锁：${_intOf(u['unlock_count'])} 次');
      lines.add('深夜使用：${_minutes(u['late_night_minutes'])}');
      final apps = u['top_apps'];
      final top = apps is List && apps.isNotEmpty && apps.first is Map
          ? apps.first as Map
          : null;
      if (top != null) {
        lines.add('最常用：${top['label']} ${_intOf(top['minutes'])} 分钟');
      }
    }
    return lines.join('\n').trim();
  }

  Future<Map<String, dynamic>?> _dailyRoot(String method) async {
    String? body;
    try {
      body = await _channel.invokeMethod<String>(method, {
        'days': 1,
        'includeToday': false,
      });
    } catch (_) {
      return null;
    }
    if (body == null || body.trim().isEmpty) return null;
    try {
      final value = jsonDecode(body);
      return value is Map ? Map<String, dynamic>.from(value) : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _firstDay(Map<String, dynamic>? root) {
    final data = root?['data'];
    if (data is! Map) return null;
    final days = data['days'];
    if (days is! List || days.isEmpty) return null;
    final first = days.first;
    return first is Map ? Map<String, dynamic>.from(first) : null;
  }

  String _errorOf(Map<String, dynamic>? root) {
    final text = '${root?['error'] ?? ''}'.trim();
    return text.isEmpty || text == 'null' ? '无返回' : text;
  }

  String _minutes(Object? value) {
    final n = value is num ? value.toInt() : int.tryParse('${value ?? ''}');
    if (n == null) return '—';
    return n >= 60 ? '${n ~/ 60} 小时 ${n % 60} 分钟' : '$n 分钟';
  }

  String _workoutNames(Object? raw) {
    if (raw is! List || raw.isEmpty) return '—';
    final parts = <String>[];
    for (final item in raw) {
      if (item is! Map) continue;
      parts.add('${item['type']} ${_intOf(item['minutes'])} 分钟');
    }
    return parts.isEmpty ? '—' : parts.join('、');
  }

  int _intOf(Object? raw) {
    if (raw is num) return raw.toInt();
    return int.tryParse('${raw ?? ''}') ?? 0;
  }

  Future<void> _openAppleGuide() async {
    final uri = Uri.parse(_appleGuideUrl);
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok) await _showUrlFallback(uri.toString());
  }

  Future<void> _showUrlFallback(String url) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('了解导出方式'),
        content: SelectableText(url),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
            child: const Text('复制链接'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return SubPage(
      title: '健康数据获取',
      subtitle: '用机情况 + 运动睡眠，每天自动读取',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _refresh,
      note: '健康数据放在你手机本地，助手只在你授权后按天读取；关掉系统授权就立即停止。',
      children: [
        if (_loading)
          const LoadingBlock()
        else if (status == null)
          ErrorBlock(reason: '读不到系统授权状态', onRetry: _refresh)
        else ...[
          _OverviewCard(status: status),
          SectionHeader(title: '云端同步', trailing: '登录后自动推送'),
          const _HealthSyncCard(),
          SectionHeader(title: '采集项', trailing: '点一次授权，逐项可关'),
          _CollectCard(
            usageOk: status.usageAccess,
            hcStatus: status.availability,
            granted: _granted,
            activityOk: _activityOk,
            onAuthorizeHealth: _authorizeHealth,
            onOpenUsage: _openUsageSettings,
            onOpenSystem: _openSystemSettings,
            onActivityPermission: _requestActivity,
          ),
          SectionHeader(title: '手表 / 手环', trailing: '走 Health Connect，不直连私有协议'),
          _WatchCard(
            hcStatus: status.availability,
            onOpenAppleGuide: _openAppleGuide,
          ),
          SectionHeader(title: '试读一次', trailing: '确认数据真的拿得到'),
          _TestCard(testing: _testing, result: _testResult, onTest: _test),
          SectionHeader(title: '步数来源', trailing: '看看 HC 里到底有没有历史'),
          _StepSourcesCard(
            loading: _sourcesLoading,
            error: _sourcesError,
            sources: _stepSources,
            onCheck: _loadStepSources,
          ),
        ],
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.status});

  final HealthStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final String healthDetail;
    if (status.availability == 'update_required') {
      healthDetail = 'Health Connect 需更新';
    } else if (status.availability != 'available') {
      healthDetail = '设备不支持';
    } else if (status.granted == 0) {
      healthDetail = '未授权';
    } else {
      healthDetail = '${status.granted}/${status.total} 项已授权';
    }
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '数据源状态',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _StatusRow(
            name: '用机情况',
            detail: status.usageAccess ? '已授权' : '未授权',
            on: status.usageAccess,
          ),
          const SizedBox(height: 8),
          _StatusRow(
            name: '健康数据',
            detail: healthDetail,
            on: status.available && status.granted > 0,
          ),
        ],
      ),
    );
  }
}

class _HealthSyncCard extends StatelessWidget {
  const _HealthSyncCard();

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return ValueListenableBuilder<HealthSyncState>(
      valueListenable: HealthSync.instance.state,
      builder: (context, sync, _) {
        final last = sync.lastSyncAt;
        final lastText = last == null
            ? '尚未同步'
            : DateFormat('MM-dd HH:mm').format(last);
        return OctopCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '健康数据定时回传云端',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: c.textPrimary,
                          ),
                        ),
                        Text(
                          '健康 90 天 + 用机 14 天，按天合并；只推你自己的数据。',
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
                  PillButton(
                    text: sync.syncing ? '同步中…' : '立即同步',
                    filled: true,
                    onTap: sync.syncing
                        ? null
                        : () => unawaited(
                            HealthSync.instance.syncNow(force: true),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _StatusRow(
                name: '最近同步',
                detail: lastText,
                on: last != null,
              ),
              const SizedBox(height: 8),
              _StatusRow(
                name: '最近条数',
                detail: '${sync.lastDayCount} 天',
                on: sync.lastDayCount > 0,
              ),
              if (sync.lastError.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  sync.lastError,
                  style: TextStyle(
                    fontSize: 11,
                    height: 16 / 11,
                    color: c.danger,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.name,
    required this.detail,
    required this.on,
  });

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

class _CollectCard extends StatelessWidget {
  const _CollectCard({
    required this.usageOk,
    required this.hcStatus,
    required this.granted,
    required this.activityOk,
    required this.onAuthorizeHealth,
    required this.onOpenUsage,
    required this.onOpenSystem,
    required this.onActivityPermission,
  });

  final bool usageOk;
  final String hcStatus;
  final Set<String> granted;
  final bool activityOk;
  final VoidCallback onAuthorizeHealth;
  final VoidCallback onOpenUsage;
  final VoidCallback onOpenSystem;
  final VoidCallback onActivityPermission;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PillButton(
                text: hcStatus == 'available' ? '授权健康数据' : '安装 Health Connect',
                filled: true,
                onTap: onAuthorizeHealth,
              ),
              const SizedBox(width: 8),
              PillButton(
                text: usageOk ? '用机已授权' : '开启用机访问',
                filled: false,
                onTap: onOpenUsage,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '在系统页打开需要的开关，再点右上角「允许」返回；返回后这里会自动刷新。',
                  style: TextStyle(
                    fontSize: 10,
                    height: 14 / 10,
                    color: c.textTertiary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PillButton(text: '系统权限页', filled: false, onTap: onOpenSystem),
            ],
          ),
          const SizedBox(height: 14),
          _ItemRow(
            name: '用机情况',
            desc: '亮屏时长、解锁次数、各 App 使用、深夜使用',
            granted: usageOk,
          ),
          _ItemRow(
            name: '运动步数',
            desc: '手机计步 + 手表同步的步数',
            granted: granted.contains(_stepsPermission),
            onAuthorize: onAuthorizeHealth,
          ),
          _ItemRow(
            name: '睡眠',
            desc: '需要手表/手环或睡眠 App 写入 Health Connect',
            granted: granted.contains(_sleepPermission),
            onAuthorize: onAuthorizeHealth,
          ),
          _ItemRow(
            name: '心率',
            desc: '手表/手环测得的心率区间',
            granted: granted.contains(_heartPermission),
            onAuthorize: onAuthorizeHealth,
          ),
          _ItemRow(
            name: '运动记录',
            desc: '跑步、骑行、游泳等训练',
            granted: granted.contains(_exercisePermission),
            onAuthorize: onAuthorizeHealth,
          ),
          _ItemRow(
            name: '体重',
            desc: '支持写入 Health Connect 的体重秤',
            granted: granted.contains(_weightPermission),
            onAuthorize: onAuthorizeHealth,
          ),
          if (!activityOk && !granted.contains(_stepsPermission)) ...[
            const SizedBox(height: 12),
            _divider(c.borderSecondary.withValues(alpha: 0.5)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '手机计步兜底',
                        style: TextStyle(fontSize: 12, color: c.textPrimary),
                      ),
                      Text(
                        '没有手表时，用手机自带计步器估算步数（精度较低）。',
                        style: TextStyle(
                          fontSize: 10,
                          height: 14 / 10,
                          color: c.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                PillButton(
                  text: '授权',
                  filled: false,
                  onTap: onActivityPermission,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.name,
    required this.desc,
    required this.granted,
    this.onAuthorize,
  });

  final String name;
  final String desc;
  final bool granted;
  final VoidCallback? onAuthorize;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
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
          const SizedBox(width: 10),
          Tag(
            text: granted ? '已授权' : '未授权',
            color: granted ? c.success : c.textTertiary,
          ),
          if (!granted && onAuthorize != null) ...[
            const SizedBox(width: 6),
            PillButton(text: '授权', filled: false, onTap: onAuthorize),
          ],
        ],
      ),
    );
  }
}

class _WatchCard extends StatelessWidget {
  const _WatchCard({required this.hcStatus, required this.onOpenAppleGuide});

  final String hcStatus;
  final VoidCallback onOpenAppleGuide;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Android 手表 / 手环',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '先在厂商 App 里打开「Health Connect」同步，再回上面点授权：三星健康、Mi Fitness、Zepp、Google Fit 都支持。华为运动健康目前不写入 Health Connect，读不到。',
            style: TextStyle(
              fontSize: 11,
              height: 17 / 11,
              color: c.textSecondary,
            ),
          ),
          if (hcStatus != 'available') ...[
            const SizedBox(height: 6),
            Text(
              '这台 Android 设备没有可用的 Health Connect，手环数据接不进来。',
              style: TextStyle(fontSize: 11, height: 16 / 11, color: c.warning),
            ),
          ],
          const SizedBox(height: 14),
          _divider(c.borderSecondary.withValues(alpha: 0.5)),
          const SizedBox(height: 12),
          Text(
            'Apple Watch',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Apple Watch 的数据只存在 iPhone 的「健康」里，Android 的 Health Connect 读不到，也没法直接蓝牙连接。',
            style: TextStyle(
              fontSize: 11,
              height: 17 / 11,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '目前可行的两条路：① 在 iPhone「健康」里导出全部数据（ZIP），把文件发给助手；② 后续给 iPhone 端做自动同步，把手表数据推到 NAS（尚未实现）。',
            style: TextStyle(
              fontSize: 11,
              height: 17 / 11,
              color: c.textTertiary,
            ),
          ),
          const SizedBox(height: 10),
          PillButton(text: '了解导出方式', filled: false, onTap: onOpenAppleGuide),
        ],
      ),
    );
  }
}

class _StepSourcesCard extends StatelessWidget {
  const _StepSourcesCard({
    required this.loading,
    required this.error,
    required this.sources,
    required this.onCheck,
  });

  final bool loading;
  final String? error;
  final List<HealthStepSource>? sources;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Health Connect 里的步数记录',
                      style: TextStyle(fontSize: 14, color: c.textPrimary),
                    ),
                    Text(
                      '按来源 App / 设备分组；空就说明 HC 里本来没有历史。',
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
              PillButton(
                text: loading ? '检查中…' : '检查',
                filled: false,
                onTap: loading ? null : onCheck,
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(
              error!,
              style: TextStyle(fontSize: 11, color: c.danger),
            ),
          ],
          if (sources != null) ...[
            const SizedBox(height: 12),
            if (sources!.isEmpty)
              Text(
                '近 90 天没有任何步数记录。',
                style: TextStyle(fontSize: 11, color: c.textTertiary),
              )
            else
              for (final item in sources!) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item.packageName}${item.model.isEmpty ? '' : ' · ${item.model}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: c.textPrimary),
                      ),
                    ),
                    Text(
                      '${item.count} 条 · ${item.steps} 步',
                      style: TextStyle(fontSize: 11, color: c.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.first} → ${item.last}',
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
                const SizedBox(height: 8),
              ],
          ],
        ],
      ),
    );
  }
}

class _TestCard extends StatelessWidget {
  const _TestCard({
    required this.testing,
    required this.result,
    required this.onTest,
  });

  final bool testing;
  final String result;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '读取最近一天',
                      style: TextStyle(fontSize: 14, color: c.textPrimary),
                    ),
                    Text(
                      '走的是和助手完全相同的读取路径；返回空或报错就说明授权还没配好。',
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
              PillButton(
                text: testing ? '读取中…' : '试读',
                filled: false,
                onTap: onTest,
              ),
            ],
          ),
          if (result.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              result,
              style: TextStyle(
                fontSize: 11,
                height: 18 / 11,
                color: c.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Widget _divider(Color color) => Container(height: 1, color: color);
