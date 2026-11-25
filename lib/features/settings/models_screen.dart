import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

class ModelsScreen extends ConsumerStatefulWidget {
  const ModelsScreen({super.key});

  @override
  ConsumerState<ModelsScreen> createState() => _ModelsScreenState();
}

class _ModelsScreenState extends ConsumerState<ModelsScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  List<Map<String, dynamic>> _providers = const [];
  String _activeProvider = '';
  String _activeModel = '';
  bool _loading = true;
  String? _error;
  String? _busy;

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
    final providers = await _hub.adminProviders();
    final active = await _hub.activeModel();
    if (!mounted) return;
    var provider = '';
    var model = '';
    if (active.ok) {
      final obj = jsonObj(active.body);
      provider = '${obj?['provider_name'] ?? ''}';
      model = '${obj?['model'] ?? ''}';
    }
    setState(() {
      _loading = false;
      _providers = providers.ok
          ? (jsonList(providers.body) ?? const [])
          : const [];
      _activeProvider = provider;
      _activeModel = model;
      if (!providers.ok) _error = reasonOf(providers);
    });
  }

  Future<void> _setDefault(String provider, String model) async {
    setState(() => _busy = '$provider/$model');
    final res = await _hub.setActiveModel(provider, model);
    if (!mounted) return;
    setState(() {
      _busy = null;
      if (!res.ok) _error = reasonOf(res);
    });
    if (res.ok) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SubPage(
      title: '模型配置',
      subtitle: '它用哪个脑子',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '点某个模型右边的「设为默认」，就是全局默认模型；单个专家自己的模型在专家详情页里看。',
      children: [
        OctopCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.bgSecondary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Center(
                      child: HubIcon(
                        HubGlyph.model,
                        color: c.brand,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '全局默认模型',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        Text(
                          '所有未单独指定的专家都走这条配置',
                          style: TextStyle(
                            fontSize: 10,
                            color: c.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Tag(
                    text: '${_providers.length} 个服务商',
                    color: c.brand,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: _activeModel.isEmpty
                      ? c.warningText.withValues(alpha: 0.08)
                      : c.bgSecondary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _activeModel.isEmpty
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '还没设全局默认模型',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: c.warningText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '各专家会用自己的配置；在下方模型行点「设为默认」即可。',
                            style: TextStyle(
                              fontSize: 11,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _activeModel,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '来自 $_activeProvider',
                            style: TextStyle(
                              fontSize: 11,
                              color: c.textTertiary,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null && _providers.isEmpty)
          const EmptyHint(text: '还没有服务商。去网页端加一个。'),
        for (final provider in _providers)
          _ProviderCard(
            provider: provider,
            activeProvider: _activeProvider,
            activeModel: _activeModel,
            busy: _busy,
            onSetDefault: _setDefault,
          ),
      ],
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    required this.provider,
    required this.activeProvider,
    required this.activeModel,
    required this.busy,
    required this.onSetDefault,
  });

  final Map<String, dynamic> provider;
  final String activeProvider;
  final String activeModel;
  final String? busy;
  final void Function(String provider, String model) onSetDefault;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final name = '${provider['name'] ?? provider['provider_name'] ?? ''}';
    final baseUrl = '${provider['base_url'] ?? ''}';
    final key = '${provider['api_key'] ?? ''}';
    final keyPrefix = key.length > 4 ? key.substring(0, 4) : key;
    final models = provider['models'] is List
        ? (provider['models'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Tag(text: '${models.length} 个模型', color: c.brand),
            ],
          ),
          if (baseUrl.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              baseUrl,
              style: TextStyle(fontSize: 10, color: c.textTertiary),
            ),
          ],
          if (keyPrefix.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              '密钥 $keyPrefix…',
              style: TextStyle(fontSize: 10, color: c.textTertiary),
            ),
          ],
          const SizedBox(height: 10),
          if (models.isEmpty)
            Text(
              '这个服务商下还没有模型。',
              style: TextStyle(fontSize: 12, color: c.textTertiary),
            )
          else
            for (var i = 0; i < models.length; i++) ...[
              if (i > 0)
                Divider(height: 12, color: c.borderSecondary),
              _ModelRow(
                provider: name,
                model: models[i],
                active:
                    activeProvider == name && activeModel == '${models[i]['name'] ?? models[i]['model'] ?? ''}',
                busy: busy == '$name/${models[i]['name'] ?? models[i]['model'] ?? ''}',
                onSetDefault: onSetDefault,
              ),
            ],
        ],
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.provider,
    required this.model,
    required this.active,
    required this.busy,
    required this.onSetDefault,
  });

  final String provider;
  final Map<String, dynamic> model;
  final bool active;
  final bool busy;
  final void Function(String provider, String model) onSetDefault;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final name = '${model['name'] ?? model['model'] ?? ''}';
    final enabled = model['enabled'] != false;
    final contextWindow = model['context_window'];
    final visibility = '${model['visibility'] ?? ''}';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: enabled ? c.textPrimary : c.textTertiary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                [
                  if (contextWindow != null) '上下文 $contextWindow',
                  if (visibility.isNotEmpty && visibility != 'null')
                    visibility,
                  if (!enabled) '未启用',
                ].join(' · '),
                style: TextStyle(fontSize: 10, color: c.textTertiary),
              ),
            ],
          ),
        ),
        if (active)
          Tag(text: '当前默认', color: c.success)
        else if (enabled)
          PillButton(
            text: busy ? '设置中…' : '设为默认',
            filled: false,
            onTap: busy ? null : () => onSetDefault(provider, name),
          ),
      ],
    );
  }
}
