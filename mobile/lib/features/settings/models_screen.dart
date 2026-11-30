import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

/// 模型配置（网页端「模型配置」）。
///
/// 接口：
///   GET /api/admin/providers        服务商 + 全部模型（含 enabled / context_window / visibility）
///   GET /api/providers/active-model 全局默认模型（没设过就是两个空串）
///   PUT /api/providers/active-model 设全局默认 {provider_name, model}
///
/// 只做「切换全局默认模型」这一种写操作：可逆、语义明确、不涉及密钥。
/// 加服务商、改 base_url、填 API Key 全部留给网页端——手机上填密钥容易输错还不好核对。
/// api_key 服务端是明文返回的，这里只显示前 4 位，不整串打在屏幕上。
class ModelsScreen extends ConsumerStatefulWidget {
  const ModelsScreen({super.key});

  @override
  ConsumerState<ModelsScreen> createState() => _ModelsScreenState();
}

class _ModelsScreenState extends ConsumerState<ModelsScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));

  List<Map<String, dynamic>> _providers = const [];
  bool _providersLoading = true;
  bool _providersReady = false;
  String? _providersError;
  String? _actionError;
  String _activeProvider = '';
  String _activeModel = '';
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _providersLoading = true;
      _providersReady = false;
      _providersError = null;
    });
    final providers = await _hub.adminProviders();
    final active = await _hub.activeModel();
    if (!mounted) return;

    var provider = '';
    var model = '';
    if (active.ok) {
      final obj = jsonObj(active.body);
      if (obj != null) {
        provider = strOf(obj, ['provider_name']);
        model = strOf(obj, ['model']);
      }
    }

    setState(() {
      _providersLoading = false;
      _activeProvider = provider;
      _activeModel = model;
      if (!providers.ok) {
        _providersError = reasonOf(providers);
        _providers = const [];
      } else {
        final list = jsonList(providers.body);
        if (list == null) {
          _providersError = '返回的不是列表：${_take(providers.body, 80)}';
          _providers = const [];
        } else {
          _providers = list;
          _providersReady = true;
        }
      }
    });
  }

  Future<void> _setDefault(String provider, String model) async {
    setState(() {
      _busy = '$provider/$model';
      _actionError = null;
    });
    final res = await _hub.setActiveModel(provider, model);
    if (!mounted) return;
    setState(() => _busy = null);
    if (res.ok) {
      await _load();
    } else {
      setState(() => _actionError = reasonOf(res));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: '模型配置',
      subtitle: '它用哪个脑子',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '点某个模型右边的「设为默认」，就是全局默认模型；单个专家自己的模型在专家详情页里看。',
      children: [
        if (_actionError != null)
          ErrorBlock(
            reason: _actionError!,
            onRetry: () => setState(() => _actionError = null),
          ),
        Column(
          children: [
            _SummaryCard(
              activeProvider: _activeProvider,
              activeModel: _activeModel,
              providerCount: _providersReady ? _providers.length : null,
            ),
            const SizedBox(height: 10),
            const _ReadonlyCard(
              title: '服务商与密钥由网页端维护',
              description:
                  '手机端只读取结果并切换全局默认；添加服务商、改 base_url、填 API Key 都请到网页端完成。',
            ),
          ],
        ),
        if (_providersLoading)
          const _LoadingCard(text: '正在读取服务商和模型…')
        else if (_providersError != null)
          _ErrorCard(reason: _providersError!, onRetry: _load)
        else if (_providersReady) ...[
          if (_providers.isEmpty) const _EmptyCard(text: '还没有服务商。去网页端加一个。'),
          _SectionHeader(
            title: '服务商与可用模型',
            description: '同一个服务商下只有已启用的模型能设为默认；密钥只显示前 4 位。',
            trailing: '${_providers.length} 个',
          ),
          for (final provider in _providers)
            _ProviderCard(
              provider: provider,
              activeProvider: _activeProvider,
              activeModel: _activeModel,
              busy: _busy,
              onSetDefault: _setDefault,
            ),
        ],
      ],
    );
  }
}

String _take(String value, int max) =>
    value.length > max ? value.substring(0, max) : value;

int _intVal(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

List<Map<String, dynamic>> _mapList(Object? value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList(growable: false);
}

// ────────────────────────── 概览 ──────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.activeProvider,
    required this.activeModel,
    required this.providerCount,
  });

  final String activeProvider;
  final String activeModel;
  final int? providerCount;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
      ),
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
                  child: HubIcon(HubGlyph.model, color: c.brand, size: 22),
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
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              if (providerCount != null)
                Tag(text: '$providerCount 个服务商', color: c.brand),
            ],
          ),
          const SizedBox(height: 14),
          if (activeModel.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: c.warningText.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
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
                    style: TextStyle(fontSize: 11, color: c.textSecondary),
                  ),
                ],
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: c.bgSecondary,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    activeModel,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '来自 $activeProvider',
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ReadonlyCard extends StatelessWidget {
  const _ReadonlyCard({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.bgSecondary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          HubIcon(HubGlyph.storage, color: c.textTertiary, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 10,
                    height: 15 / 10,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.description,
    this.trailing,
  });

  final String title;
  final String description;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 10,
                    height: 15 / 10,
                    color: c.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Text(
              trailing!,
              style: TextStyle(fontSize: 10, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

// ────────────────────────── 服务商 ──────────────────────────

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
    final name = strOf(provider, ['name']);
    final models = _mapList(provider['models']);
    final enabled = models.where((m) => m['enabled'] == true).toList();
    final key = strOf(provider, ['api_key']);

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
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.bgSecondary,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: HubIcon(HubGlyph.cloud, color: c.brand, size: 18),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${strOf(provider, ['kind'])} · ${strOf(provider, ['base_url'])}',
                      style: TextStyle(
                        fontSize: 10,
                        height: 15 / 10,
                        color: c.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              Tag(
                text: '启用 ${enabled.length}/${models.length}',
                color: enabled.isEmpty ? c.danger : c.success,
              ),
            ],
          ),
          if (key.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '密钥 ${key.length > 4 ? key.substring(0, 4) : key}********',
              style: TextStyle(fontSize: 10, color: c.textTertiary),
            ),
          ],
          const SizedBox(height: 10),
          Text('可用模型', style: TextStyle(fontSize: 11, color: c.textTertiary)),
          const SizedBox(height: 6),
          if (enabled.isEmpty)
            Text(
              '这个服务商没有一个模型被启用',
              style: TextStyle(fontSize: 11, color: c.textSecondary),
            )
          else
            for (var i = 0; i < enabled.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _ModelRow(
                provider: name,
                model: enabled[i],
                active:
                    activeProvider == name &&
                    activeModel == strOf(enabled[i], ['id', 'name']),
                busy: busy == '$name/${strOf(enabled[i], ['id', 'name'])}',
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
    final modelId = strOf(model, ['id', 'name']);
    final ctx = _intVal(model['context_window']);
    final inputs = model['input'] is List
        ? (model['input'] as List).map((e) => '$e').join('/')
        : '';
    final meta = <String>[
      if (ctx > 0) '上下文 ${ctx ~/ 1000}k',
      if (inputs.isNotEmpty) inputs,
    ].join(' · ');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.bgSecondary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  modelId,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: c.textPrimary,
                  ),
                ),
                Text(
                  meta,
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (active)
            Tag(text: '默认', color: c.brand)
          else if (busy)
            Text('…', style: TextStyle(fontSize: 12, color: c.textTertiary))
          else
            PillButton(
              text: '设为默认',
              filled: false,
              onTap: () => onSetDefault(provider, modelId),
            ),
        ],
      ),
    );
  }
}

// ────────────────────────── 状态卡 ──────────────────────────

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.brand),
          ),
          const SizedBox(width: 10),
          Text(text, style: TextStyle(fontSize: 12, color: c.textSecondary)),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.reason, required this.onRetry});

  final String reason;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '读取失败：$reason',
            style: TextStyle(fontSize: 12, height: 17 / 12, color: c.danger),
          ),
          const SizedBox(height: 10),
          PillButton(text: '重试', filled: false, onTap: onRetry),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.bgSecondary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: HubIcon(HubGlyph.cloud, color: c.textTertiary, size: 18),
            ),
          ),
          const SizedBox(height: 8),
          Text(text, style: TextStyle(fontSize: 12, color: c.textTertiary)),
        ],
      ),
    );
  }
}
