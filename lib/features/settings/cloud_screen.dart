import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

class CloudScreen extends ConsumerStatefulWidget {
  const CloudScreen({super.key});

  @override
  ConsumerState<CloudScreen> createState() => _CloudScreenState();
}

class _CloudScreenState extends ConsumerState<CloudScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  Map<String, dynamic>? _status;
  Map<String, dynamic>? _instances;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final status = await _hub.cloudStatus();
    final instances = await _hub.cloudInstances();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _status = status.ok ? jsonObj(status.body) : null;
      _instances = instances.ok ? jsonObj(instances.body) : null;
      if (!status.ok && !instances.ok) _error = reasonOf(status);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final status = _status;
    final instances = _instances;
    final authorized = status?['authorized'] == true;
    final list = instances?['instances'];
    return SubPage(
      title: '云端协同',
      subtitle: '腾讯云主机概况',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '手机端只读；授权与实例管理在网页端。',
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading) ...[
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusDot(
                      color: authorized ? c.success : c.warningText,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      authorized ? '已授权腾讯云' : '未授权腾讯云',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
                if (status != null) ...[
                  const SizedBox(height: 8),
                  KvRow(label: '状态', value: '${status['state'] ?? '—'}'),
                  KvRow(
                    label: '到期',
                    value: '${status['expires_at'] ?? '—'}',
                  ),
                  KvRow(
                    label: '剩余',
                    value: '${status['remaining_seconds'] ?? '—'} 秒',
                  ),
                  KvRow(
                    label: '可刷新',
                    value: status['can_refresh'] == true ? '是' : '否',
                  ),
                ],
              ],
            ),
          ),
          if (list is List) ...[
            const SizedBox(height: 14),
            SectionHeader(title: '实例', trailing: '${list.length} 台'),
            const SizedBox(height: 8),
            if (list.isEmpty)
              const EmptyHint(text: '没有实例。')
            else
              for (final item in list.whereType<Map>())
                OctopCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item['name'] ?? item['instance_id'] ?? '实例'}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (item['region'] != null) '${item['region']}',
                          if (item['state'] != null) '${item['state']}',
                          if (item['public_ip'] != null)
                            '${item['public_ip']}',
                        ].join(' · '),
                        style: TextStyle(fontSize: 11, color: c.textTertiary),
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ],
    );
  }
}
