import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/knowledge_v2_api.dart';
import '../../core/api/octop_api.dart';
import '../../core/model/knowledge_v2.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../settings/settings_common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';

class KnowledgeFolderScreen extends ConsumerStatefulWidget {
  const KnowledgeFolderScreen({super.key, required this.kbId});

  final String kbId;

  @override
  ConsumerState<KnowledgeFolderScreen> createState() =>
      _KnowledgeFolderScreenState();
}

class _KnowledgeFolderScreenState extends ConsumerState<KnowledgeFolderScreen> {
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  late final KnowledgeV2Api _v2 = KnowledgeV2Api(ref.read(octopClientProvider));

  String _name = '知识库';
  String _description = '';
  Tree? _tree;
  final List<Node> _path = [];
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
    final overview = await _v2.overview();
    final treeRes = await _v2.tree(widget.kbId);
    if (!mounted) return;
    if (!treeRes.ok) {
      setState(() {
        _loading = false;
        _error = '知识库没取到：HTTP ${treeRes.code}';
      });
      return;
    }
    final tree = KnowledgeV2.parseTree(treeRes.body);
    var name = _name;
    var desc = _description;
    if (overview.ok) {
      final parsed = KnowledgeV2.parseOverview(overview.body);
      final collection = parsed?.collections
          .where((c) => c.id == widget.kbId)
          .toList(growable: false);
      if (collection != null && collection.isNotEmpty) {
        name = collection.first.name;
        desc = collection.first.description;
      }
    }
    setState(() {
      _tree = tree;
      _name = name;
      _description = desc;
      _loading = false;
    });
  }

  String? get _folderId => _path.isEmpty ? null : _path.last.nodeId;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final tree = _tree;
    final folders = tree?.childFolders(_folderId) ?? const <Node>[];
    final docs = tree?.documentsIn(_folderId) ?? const <Document>[];

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 10, 0),
            child: Row(
              children: [
                Pressable(
                  onTap: () {
                    if (_path.isNotEmpty) {
                      setState(() => _path.removeLast());
                    } else {
                      Navigator.of(context).maybePop();
                    }
                  },
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: OctopIcon(
                        'chevron-left',
                        size: 22,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Pressable(
                  onTap: _load,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: OctopIcon(
                        'refresh-cw',
                        size: 20,
                        color: c.textTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _path.isEmpty ? _name : _path.last.name,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 32 / 26,
                    color: c.textPrimary,
                  ),
                ),
                if (_description.trim().isNotEmpty && _path.isEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: c.textTertiary,
                    ),
                  ),
                ],
                if (_path.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 26,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _Crumb(
                          label: _name,
                          onTap: () => setState(() => _path.clear()),
                        ),
                        for (var i = 0; i < _path.length; i++) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              '/',
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textTertiary,
                              ),
                            ),
                          ),
                          _Crumb(
                            label: _path[i].name,
                            onTap: () => setState(
                              () => _path.removeRange(i + 1, _path.length),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? Center(
                    child: Text(
                      '加载中…',
                      style: TextStyle(fontSize: 13, color: c.textTertiary),
                    ),
                  )
                : _error != null
                    ? ListView(
                        padding: const EdgeInsets.all(18),
                        children: [
                          ErrorBlock(reason: _error!, onRetry: _load),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
                        children: [
                          if (folders.isEmpty && docs.isEmpty)
                            const EmptyHint(text: '这个文件夹是空的。'),
                          for (final folder in folders)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: OctopCard(
                                onTap: () =>
                                    setState(() => _path.add(folder)),
                                child: Row(
                                  children: [
                                    OctopIcon(
                                      'folder',
                                      size: 20,
                                      color: c.brand,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        folder.name,
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: c.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '›',
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: c.textTertiary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          for (final doc in docs)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: OctopCard(
                                onTap: () => _preview(doc),
                                child: Row(
                                  children: [
                                    OctopIcon(
                                      _iconOf(doc),
                                      size: 20,
                                      color: c.textSecondary,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            doc.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 15,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            [
                                              doc.kind,
                                              _sizeLabel(doc.size),
                                              _statusLabel(doc.status),
                                            ].join(' · '),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: c.textTertiary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '›',
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: c.textTertiary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Future<void> _preview(Document doc) async {
    final c = context.octop;
    final res = await _api.getTextDocument(widget.kbId, doc.documentId);
    if (!mounted) return;
    String text = '';
    if (res.ok) {
      try {
        final body = res.body;
        if (body.trim().startsWith('{')) {
          final map = jsonDecodeMap(body);
          text = '${map?['text'] ?? map?['content'] ?? ''}';
        } else {
          text = body;
        }
      } catch (_) {
        text = res.body;
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
        child: Container(
          height: MediaQuery.sizeOf(context).height * 0.86,
          decoration: BoxDecoration(
            color: c.bgElevated,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        doc.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    Pressable(
                      onTap: () => Navigator.pop(context),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.close,
                          size: 18,
                          color: c.textTertiary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: c.borderSecondary),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: SelectableText(
                    text.trim().isEmpty ? '这个文档没有可预览的文本。' : text,
                    style: TextStyle(
                      fontSize: 14,
                      height: 22 / 14,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _iconOf(Document doc) {
    final name = doc.title.toLowerCase();
    if (_isImage(name, doc.mime)) return 'image';
    if (name.endsWith('.md') || name.endsWith('.txt')) return 'file-text';
    return 'file';
  }

  bool _isImage(String name, String mime) =>
      mime.startsWith('image/') ||
      name.endsWith('.png') ||
      name.endsWith('.jpg') ||
      name.endsWith('.jpeg') ||
      name.endsWith('.webp') ||
      name.endsWith('.gif');

  String _statusLabel(String status) {
    return switch (status.toLowerCase()) {
      'ready' => '已就绪',
      'processing' => '处理中',
      'failed' => '失败',
      _ => status,
    };
  }

  String _sizeLabel(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: c.brand.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12, color: c.textSecondary),
        ),
      ),
    );
  }
}

Map<String, dynamic>? jsonDecodeMap(String body) {
  try {
    final value = jsonDecode(body);
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  } catch (_) {
    return null;
  }
}
