import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_api.dart';
import '../../core/model/api_parse.dart';
import '../../core/model/models.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/icons/octop_icons.dart';
import 'settings_common.dart';

/// 领域模板（设置 → 领域模板）。
///
/// 对应 GET /api/workers/templates + POST /api/workers/from-template。
/// 这里只负责「招人」：创建出来的 worker 挂在当前根下面，出现在「团队」页，
/// 只读、不能直接与用户对话——真正说话的是根。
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
  bool _busy = false;
  String? _message;
  bool _messageError = false;

  bool get _zh => WidgetsBinding.instance.platformDispatcher.locale.languageCode
      .startsWith('zh');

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
        // 接口不可用时解析出空列表即可，页面给空态而不是崩。
        _items = ApiParse.workerTemplates(res.body);
      } else {
        _error = reasonOf(res);
      }
    });
  }

  Future<void> _openCreateDialog(WorkerTemplateItem template) async {
    if (_busy) return;
    final zh = _zh;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _CreateDialog(
        template: template,
        zh: zh,
        onCreate: (name) async {
          setState(() => _busy = true);
          final res = await _api.createWorkerFromTemplate(
            template.id,
            name.isEmpty ? null : name,
          );
          if (!mounted) return '创建失败';
          if (!res.ok) {
            setState(() {
              _busy = false;
              _message = '创建失败：${reasonOf(res)}';
              _messageError = true;
            });
            return '创建失败';
          }
          final payload = jsonObj(res.body);
          final created = payload?['created'] is bool
              ? payload!['created'] as bool
              : true;
          final restored = payload?['restored'] is bool
              ? payload!['restored'] as bool
              : false;
          final localized = _localizedName(template, zh);
          setState(() {
            _busy = false;
            _message = created
                ? '已创建「$localized」，团队列表已刷新。'
                : restored
                ? '「$localized」已恢复，团队列表已刷新。'
                : '这个领域已经有「$localized」，没有重复创建。';
            _messageError = false;
          });
          ref.read(workspaceProvider.notifier).refresh();
          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = _zh;
    return SubPage(
      title: '领域模板',
      subtitle: '从模板招一个领域 worker，由根统一调度',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '创建后 worker 会出现在「团队」页，只读、不能直接和用户聊天。模板接口不可用时这里会显示空态。',
      children: [
        if (_message != null)
          _MessageBanner(text: _message!, error: _messageError),
        if (_loading)
          const LoadingBlock()
        else if (_error != null)
          ErrorBlock(reason: _error!, onRetry: _load)
        else if (_items.isEmpty)
          const EmptyHint(text: '还没有可用的领域模板。等后端提供 /api/workers/templates 后再来。')
        else
          for (final template in _items)
            _TemplateCard(
              template: template,
              zh: zh,
              busy: _busy,
              onCreate: () => _openCreateDialog(template),
            ),
      ],
    );
  }
}

class _CreateDialog extends StatefulWidget {
  const _CreateDialog({
    required this.template,
    required this.zh,
    required this.onCreate,
  });

  final WorkerTemplateItem template;
  final bool zh;
  final Future<String?> Function(String name) onCreate;

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await widget.onCreate(_controller.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final template = widget.template;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        backgroundColor: c.bgElevated,
        title: Text(
          '创建 ${_localizedName(template, widget.zh)}',
          style: TextStyle(color: c.textPrimary),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                template.displayDescription.isNotEmpty
                    ? template.displayDescription
                    : '会以当前根为上级，按模板配置领域、默认工具与记忆结构。',
                style: TextStyle(
                  fontSize: 13,
                  height: 19 / 13,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: true,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: '名称（可选）',
                  hintText: _localizedName(template, widget.zh),
                  labelStyle: TextStyle(color: c.textSecondary),
                  hintStyle: TextStyle(color: c.textTertiary),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: c.borderInput),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: c.brand),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? '创建中…' : '确认创建'),
          ),
        ],
      ),
    );
  }
}

String _localizedName(WorkerTemplateItem template, bool zh) {
  if (zh) {
    if (template.labelZh.isNotEmpty) return template.labelZh;
    if (template.labelEn.isNotEmpty) return template.labelEn;
    return template.id;
  }
  if (template.labelEn.isNotEmpty) return template.labelEn;
  if (template.labelZh.isNotEmpty) return template.labelZh;
  return template.id;
}

/// memory_schema 可能是长 JSON 或短 code；徽章只放前 18 个字符。
String _shortSchema(String raw) {
  var trimmed = raw.trim();
  while (trimmed.isNotEmpty && '{}"'.contains(trimmed[0])) {
    trimmed = trimmed.substring(1);
  }
  while (trimmed.isNotEmpty && '{}"'.contains(trimmed[trimmed.length - 1])) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  return trimmed.length <= 18 ? trimmed : '${trimmed.substring(0, 17)}…';
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner({required this.text, required this.error});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final color = error ? c.danger : c.success;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, height: 18 / 12, color: color),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.zh,
    required this.busy,
    required this.onCreate,
  });

  final WorkerTemplateItem template;
  final bool zh;
  final bool busy;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final domain = domainLabel(template.domain);
    final desc = zh
        ? (template.descriptionZh.isNotEmpty
              ? template.descriptionZh
              : template.descriptionEn)
        : (template.descriptionEn.isNotEmpty
              ? template.descriptionEn
              : template.descriptionZh);

    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.brand.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: OctopIcon('brain', size: 20, color: c.brand),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _localizedName(template, zh),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                    if (zh && template.labelEn.isNotEmpty)
                      Text(
                        template.labelEn,
                        style: TextStyle(fontSize: 10, color: c.textTertiary),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PillButton(
                text: busy ? '创建中…' : '创建',
                filled: true,
                onTap: busy ? null : onCreate,
              ),
            ],
          ),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              desc,
              style: TextStyle(
                fontSize: 12,
                height: 18 / 12,
                color: c.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (domain != null) Tag(text: '领域 · $domain', color: c.brand),
              Tag(
                text: '${template.defaultTools.length} 个工具',
                color: c.textTertiary,
              ),
              if (template.memorySchema.isNotEmpty)
                Tag(
                  text: '记忆 · ${_shortSchema(template.memorySchema)}',
                  color: c.success,
                ),
            ],
          ),
          if (template.defaultTools.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              template.defaultTools.take(5).join(' · '),
              style: TextStyle(
                fontSize: 10,
                height: 15 / 10,
                color: c.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
