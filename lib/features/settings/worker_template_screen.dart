import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/model/api_parse.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/icons/hub_icons.dart';
import 'settings_common.dart';

class WorkerTemplateScreen extends ConsumerStatefulWidget {
  const WorkerTemplateScreen({super.key});

  @override
  ConsumerState<WorkerTemplateScreen> createState() =>
      _WorkerTemplateScreenState();
}

class _WorkerTemplateScreenState extends ConsumerState<WorkerTemplateScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  List<WorkerTemplateItem> _items = const [];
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
    final res = await _api.workerTemplates();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.ok) {
        _items = ApiParse.workerTemplates(res.body);
      } else {
        _error = reasonOf(res);
      }
    });
  }

  Future<void> _create(WorkerTemplateItem item) async {
    final c = context.octop;
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.bgElevated,
        title: Text(
          '从「${item.labelZh}」招一个领域 worker',
          style: TextStyle(color: c.textPrimary),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: c.textPrimary),
          decoration: const InputDecoration(hintText: '名字（可空）'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    setState(() => _busy = item.id);
    final res = await _api.createWorkerFromTemplate(
      item.id,
      name.isEmpty ? null : name,
    );
    if (!mounted) return;
    setState(() => _busy = null);
    if (res.ok) {
      await ref.read(workspaceProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('领域 worker 已创建')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(reasonOf(res))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SubPage(
      title: '领域模板',
      subtitle: '从模板招领域 worker',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: 'worker 是根下面的领域专家；创建后由根调度，用户仍然只和根对话。',
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null && _items.isEmpty)
          const EmptyHint(text: '还没有可用的领域模板。'),
        for (final item in _items)
          OctopCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    HubIcon(HubGlyph.user, color: c.brand, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.labelZh.isEmpty ? item.domain : item.labelZh,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    Tag(text: item.domain, color: c.brand),
                  ],
                ),
                if (item.descriptionZh.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    item.descriptionZh,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 19 / 12,
                      color: c.textSecondary,
                    ),
                  ),
                ],
                if (item.defaultTools.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tool in item.defaultTools.take(4))
                        Tag(text: tool, color: c.textTertiary),
                      if (item.defaultTools.length > 4)
                        Text(
                          '+${item.defaultTools.length - 4}',
                          style: TextStyle(
                            fontSize: 10,
                            color: c.textTertiary,
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                PillButton(
                  text: _busy == item.id ? '创建中…' : '招一个',
                  filled: true,
                  onTap: _busy == item.id ? null : () => _create(item),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
