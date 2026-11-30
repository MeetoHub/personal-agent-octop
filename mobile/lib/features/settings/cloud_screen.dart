import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

/// 云端协同（网页端「云端协同」），与原生 CloudScreen.kt 1:1。
///
/// 接口：
///   GET /api/cloud/status    {authorized, state, expires_at?, remaining_seconds?, can_refresh}
///   GET /api/cloud/instances {instances[], regions[], fetched_at, cached}；未授权时 HTTP 409 + detail
///
/// 注意 409 不是「出错」，是「还没授权」——这是正常业务态，必须单独说清楚，
/// 不能跟网络失败混成同一条红条，否则用户会以为服务坏了。
class CloudScreen extends ConsumerStatefulWidget {
  const CloudScreen({super.key});

  @override
  ConsumerState<CloudScreen> createState() => _CloudScreenState();
}

sealed class _Res<T> {
  const _Res();
}

class _LoadingRes<T> extends _Res<T> {
  const _LoadingRes();
}

class _FailedRes<T> extends _Res<T> {
  const _FailedRes(this.reason);

  final String reason;
}

class _ReadyRes<T> extends _Res<T> {
  const _ReadyRes(this.value);

  final T value;
}

class _CloudScreenState extends ConsumerState<CloudScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));

  _Res<Map<String, dynamic>> _status = const _LoadingRes();
  _Res<List<Map<String, dynamic>>> _instances = const _LoadingRes();
  String? _notAuthorized;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _status = const _LoadingRes();
      _instances = const _LoadingRes();
      _notAuthorized = null;
    });

    final st = await _hub.cloudStatus();
    _Res<Map<String, dynamic>> statusState;
    if (!st.ok) {
      statusState = _FailedRes(reasonOf(st));
    } else {
      final o = jsonObj(st.body);
      statusState = o == null
          ? _FailedRes('返回的不是对象：${_clip(st.body)}')
          : _ReadyRes(o);
    }

    final inst = await _hub.cloudInstances();
    _Res<List<Map<String, dynamic>>> instanceState;
    String? notAuthorized;
    if (inst.code == 409) {
      // 未授权：服务端明确说「尚未授权腾讯云」，这里不当作失败
      final detail = jsonObj(inst.body)?['detail'];
      final text = '${detail ?? ''}'.trim();
      notAuthorized = text.isEmpty || text == 'null' ? '尚未授权腾讯云' : text;
      instanceState = const _ReadyRes(<Map<String, dynamic>>[]);
    } else if (!inst.ok) {
      instanceState = _FailedRes(reasonOf(inst));
    } else {
      final o = jsonObj(inst.body);
      if (o == null) {
        instanceState = _FailedRes('返回的不是对象：${_clip(inst.body)}');
      } else {
        final arr = o['instances'];
        final list = arr is List
            ? arr
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList(growable: false)
            : const <Map<String, dynamic>>[];
        instanceState = _ReadyRes(list);
      }
    }

    if (!mounted) return;
    setState(() {
      _status = statusState;
      _instances = instanceState;
      _notAuthorized = notAuthorized;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: '云端协同',
      subtitle: '腾讯云主机概况',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '授权要走扫码登录换取临时凭据，手机端只展示状态。授权请用网页端。',
      children: [
        ..._statusSection(),
        const SectionTitle(text: '云主机'),
        ..._instanceSection(),
      ],
    );
  }

  List<Widget> _statusSection() {
    return switch (_status) {
      _LoadingRes() => const <Widget>[LoadingBlock()],
      _FailedRes(:final reason) => <Widget>[
        ErrorBlock(reason: reason, onRetry: _load),
      ],
      _ReadyRes(:final value) => <Widget>[_StatusCard(status: value)],
    };
  }

  List<Widget> _instanceSection() {
    final c = context.octop;
    final na = _notAuthorized;
    if (na != null) {
      return [
        KvCard(
          children: [
            Text(na, style: TextStyle(fontSize: 13, color: c.textSecondary)),
            const SizedBox(height: 6),
            Text(
              '在网页端「云端协同」里扫码授权后，这里会列出你的云服务器。',
              style: TextStyle(
                fontSize: 11,
                height: 16 / 11,
                color: c.textTertiary,
              ),
            ),
          ],
        ),
      ];
    }
    return switch (_instances) {
      _LoadingRes() => const <Widget>[LoadingBlock()],
      _FailedRes(:final reason) => <Widget>[
        ErrorBlock(reason: reason, onRetry: _load),
      ],
      _ReadyRes(:final value) => <Widget>[
        if (value.isEmpty) const EmptyHint(text: '这个账号下没有云主机'),
        for (final i in value) _InstanceCard(data: i),
      ],
    };
  }
}

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

String _clip(String body) => body.length > 80 ? body.substring(0, 80) : body;

String _stateLabel(String state) => switch (state) {
  'valid' => '有效',
  'expired' => '已过期',
  'missing' => '无凭据',
  _ => state.isEmpty ? '未知' : state,
};

String _ips(Map<String, dynamic> data, String key) {
  final v = data[key];
  if (v is! List) return '';
  return v.map((e) => '${e ?? ''}').join(', ');
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});

  final Map<String, dynamic> status;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final authorized = status['authorized'] == true;
    final state = strOf(status, const ['state']);
    final expiresAt = _int(status['expires_at']);
    final remaining = _int(status['remaining_seconds']);
    return KvCard(
      children: [
        Row(
          children: [
            Text(
              authorized ? '已授权' : '未授权',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: authorized ? c.textPrimary : c.textSecondary,
              ),
            ),
            const Spacer(),
            Tag(
              text: _stateLabel(state),
              color: authorized ? c.success : c.danger,
            ),
          ],
        ),
        const SizedBox(height: 8),
        KvRow(label: '状态码', value: state),
        if (expiresAt > 0) KvRow(label: '过期于', value: fmtTime(expiresAt)),
        if (remaining > 0)
          KvRow(
            label: '剩余',
            value: '${remaining ~/ 3600} 小时 ${(remaining % 3600) ~/ 60} 分',
          ),
        KvRow(label: '可自动续期', value: status['can_refresh'] == true ? '是' : '否'),
      ],
    );
  }
}

class _InstanceCard extends StatelessWidget {
  const _InstanceCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final state = strOf(data, const ['state']);
    final running = state.toLowerCase() == 'running';
    final pub = _ips(data, 'public_ips');
    final pri = _ips(data, 'private_ips');
    final os = strOf(data, const ['os_name']);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
      ),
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
                      strOf(data, const ['name', 'instance_id']),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${strOf(data, const ['region'])} · '
                      '${strOf(data, const ['zone'])}',
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tag(
                text: state.isEmpty ? '未知' : state,
                color: running ? c.success : c.textTertiary,
              ),
            ],
          ),
          const SizedBox(height: 8),
          KvRow(
            label: '配置',
            value: '${_int(data['cpu'])} 核 / ${_int(data['memory_gb'])} GB',
          ),
          if (pub.isNotEmpty) KvRow(label: '公网 IP', value: pub),
          if (pri.isNotEmpty) KvRow(label: '内网 IP', value: pri),
          if (os.isNotEmpty) KvRow(label: '系统', value: os),
        ],
      ),
    );
  }
}
