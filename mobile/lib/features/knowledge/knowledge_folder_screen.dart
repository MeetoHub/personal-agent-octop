import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/knowledge_v2_api.dart';
import '../../core/api/octop_client.dart';
import '../../core/model/knowledge_v2.dart';
import '../../core/theme/octop_theme.dart';
import '../../core/theme/octop_tokens.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/expert_avatar.dart';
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
  late final OctopClient _client = ref.read(octopClientProvider);
  late final KnowledgeV2Api _v2 = KnowledgeV2Api(_client);

  String _name = '知识库';
  String _description = '';
  Tree? _tree;
  final List<Node> _path = [];
  List<_AgentAccess> _agents = const [];
  Map<String, int> _chunkCounts = const {};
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
    var agents = _agents;
    if (overview.ok) {
      final parsed = KnowledgeV2.parseOverview(overview.body);
      final collection = parsed?.collections
          .where((c) => c.id == widget.kbId)
          .toList(growable: false);
      if (collection != null && collection.isNotEmpty) {
        name = collection.first.name;
        desc = collection.first.description;
      }
      final raw = jsonDecodeMap(overview.body);
      final rawCollections = raw?['collections'];
      if (rawCollections is List) {
        for (final item in rawCollections) {
          if (item is! Map) continue;
          final map = Map<String, dynamic>.from(item);
          final id = _idOf(map, 'collection_id', 'id');
          if (id == widget.kbId) {
            agents = _agentsOf(map);
            break;
          }
        }
      }
    }
    final chunkCounts = <String, int>{};
    final rawTree = jsonDecodeMap(treeRes.body);
    final rawDocs = rawTree?['documents'];
    if (rawDocs is List) {
      for (final item in rawDocs) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final id = _idOf(map, 'document_id', 'id');
        if (id.isEmpty) continue;
        chunkCounts[id] = _intOf(map['chunk_count']);
      }
    }
    setState(() {
      _tree = tree;
      _name = name;
      _description = desc;
      _agents = agents;
      _chunkCounts = chunkCounts;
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
                if (_agents.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 20,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _agents.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 4),
                      itemBuilder: (context, index) {
                        final agent = _agents[index];
                        return ExpertAvatar(
                          iconUrl: agent.iconUrl,
                          iconName: agent.iconName,
                          accent: _agentColor(agent.color),
                          slot: 20,
                          imageLoader: _avatarBytes,
                        );
                      },
                    ),
                  ),
                ],
                if (_description.trim().isNotEmpty && _path.isEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: c.textTertiary),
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
                    children: [ErrorBlock(reason: _error!, onRetry: _load)],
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
                            onTap: () => setState(() => _path.add(folder)),
                            child: Row(
                              children: [
                                OctopIcon(
                                  'folder-open',
                                  size: 20,
                                  color: folderTint(folder.name.hashCode),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        folder.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: c.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '文件夹',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.textTertiary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                OctopIcon(
                                  'chevron-right',
                                  size: 17,
                                  color: c.textTertiary,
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
                                      if (_docMeta(doc).isNotEmpty)
                                        Text(
                                          _docMeta(doc),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: c.textTertiary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                OctopIcon(
                                  'eye',
                                  size: 17,
                                  color: c.textTertiary,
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
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _DocumentPreviewDialog(client: _client, doc: doc),
    );
  }

  Future<Uint8List?> _avatarBytes(String url) async {
    final raw = await _client.bytes(url);
    return raw == null ? null : Uint8List.fromList(raw);
  }

  String _iconOf(Document doc) {
    final name = doc.title.toLowerCase();
    if (_isImage(name, doc.mime)) return 'image';
    if (_isAudioName(name) || doc.mime.toLowerCase().startsWith('audio/')) {
      return 'audio-lines';
    }
    if (_isLinkName(name)) return 'link';
    if (_isTextName(name)) return 'file-text';
    return 'file';
  }

  bool _isImage(String name, String mime) =>
      mime.toLowerCase().startsWith('image/') || _isImageName(name);

  String _docMeta(Document doc) {
    final parts = <String>[];
    final status = _statusLabel(doc.status);
    if (status.isNotEmpty) parts.add(status);
    final chunks = _chunkCounts[doc.documentId] ?? 0;
    if (chunks > 0) parts.add('$chunks 段');
    final size = _sizeLabel(doc.size);
    if (size.isNotEmpty) parts.add(size);
    return parts.join(' · ');
  }

  String _statusLabel(String status) {
    return switch (status.toLowerCase()) {
      '' || 'indexed' => '',
      'ready' => '已就绪',
      'processing' || 'running' || 'pending' => '处理中',
      'failed' || 'error' => '失败',
      _ => status,
    };
  }

  String _sizeLabel(int bytes) {
    if (bytes <= 0) return '';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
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

class _AgentAccess {
  const _AgentAccess({
    required this.id,
    required this.name,
    required this.iconUrl,
    required this.iconName,
    required this.color,
  });

  final String id;
  final String name;
  final String iconUrl;
  final String iconName;
  final String color;
}

class _DocumentPreviewDialog extends StatefulWidget {
  const _DocumentPreviewDialog({required this.client, required this.doc});

  final OctopClient client;
  final Document doc;

  @override
  State<_DocumentPreviewDialog> createState() => _DocumentPreviewDialogState();
}

class _DocumentPreviewDialogState extends State<_DocumentPreviewDialog> {
  String _text = '';
  Uint8List? _image;
  bool _loading = true;
  String? _error;
  bool _opening = false;

  String get _name => widget.doc.title;
  String get _docId => widget.doc.documentId;
  String get _mime => widget.doc.mime.toLowerCase();
  String get _path => '/api/knowledge-v2/documents/$_docId/content';
  bool get _isImageDoc => _isImageName(_name) || _mime.startsWith('image/');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? error;
    Uint8List? image;
    var text = '';
    if (_docId.isEmpty) {
      error = '文件信息不完整';
    } else if (_isImageDoc) {
      final bytes = await widget.client.bytes(_path);
      if (bytes == null) {
        error = '图片读不出来';
      } else {
        image = Uint8List.fromList(bytes);
      }
    } else {
      final textLike =
          _mime.startsWith('text/') ||
          _textPreviewExtensions.contains(_extensionOf(_name));
      if (!textLike) {
        error = '这个文件没有可预览的文本，可以用其他应用打开原文件。';
      } else {
        final bytes = await widget.client.bytes(_path);
        if (bytes == null) {
          error = '文件读取失败';
        } else {
          text = utf8.decode(bytes, allowMalformed: true);
          if (text.trim().isEmpty) {
            error = '这个文件没有可预览的文本，可以用其他应用打开原文件。';
          }
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
      _image = image;
      _text = text;
    });
  }

  Future<void> _openOriginal() async {
    if (_opening || _docId.isEmpty) return;
    setState(() => _opening = true);
    final bytes = await widget.client.bytes(_path);
    if (!mounted) return;
    if (bytes == null) {
      setState(() {
        _opening = false;
        _error = '原文件下载失败';
      });
      return;
    }
    final url = '${widget.client.baseUrl}$_path';
    var launched = false;
    try {
      launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      launched = false;
    }
    if (!mounted) return;
    setState(() => _opening = false);
    if (!launched) {
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('没有能打开这个文件的应用，链接已复制。')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: double.infinity,
            height: (MediaQuery.sizeOf(context).height - 32) * 0.9,
            child: GlassCard(
              borderRadius: BorderRadius.circular(26),
              contentPadding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GlassIconButton(
                        size: 36,
                        onTap: () => Navigator.pop(context),
                        child: Text(
                          '×',
                          style: TextStyle(fontSize: 22, color: c.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(child: _body(c)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _PreviewButton(
                          text: '关闭',
                          enabled: true,
                          onTap: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PreviewButton(
                          text: _opening ? '下载中…' : '用其他应用打开',
                          enabled: !_opening,
                          onTap: _openOriginal,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(OctopColors c) {
    if (_loading) {
      return Center(
        child: Text(
          '正在读…',
          style: TextStyle(fontSize: 13, color: c.textTertiary),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Text(
          _error!,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            height: 20 / 13,
            color: c.textSecondary,
          ),
        ),
      );
    }
    if (_image != null) {
      return Image.memory(
        _image!,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Center(
          child: Text(
            '图片读不出来',
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
        ),
      );
    }
    final shown = _text.length > 60000 ? _text.substring(0, 60000) : _text;
    return SingleChildScrollView(
      child: SelectableText(
        shown,
        style: TextStyle(fontSize: 13, height: 21 / 13, color: c.textPrimary),
      ),
    );
  }
}

class _PreviewButton extends StatelessWidget {
  const _PreviewButton({
    required this.text,
    required this.enabled,
    required this.onTap,
  });

  final String text;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      enabled: enabled,
      scaleDown: 0.97,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.48),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: enabled ? c.textPrimary : c.textTertiary,
          ),
        ),
      ),
    );
  }
}

const Set<String> _textPreviewExtensions = {
  'md',
  'markdown',
  'txt',
  'json',
  'csv',
  'html',
  'htm',
  'yaml',
  'yml',
};

const Set<String> _imageExtensions = {
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
  'heic',
};

const Set<String> _audioExtensions = {
  'mp3',
  'wav',
  'm4a',
  'aac',
  'flac',
  'ogg',
  'amr',
};

const Set<String> _textExtensions = {
  'md',
  'txt',
  'pdf',
  'doc',
  'docx',
  'csv',
  'json',
  'html',
};

String _extensionOf(String name) =>
    name.contains('.') ? name.split('.').last.toLowerCase() : '';

bool _isImageName(String name) => _imageExtensions.contains(_extensionOf(name));

bool _isAudioName(String name) => _audioExtensions.contains(_extensionOf(name));

bool _isLinkName(String name) =>
    name.startsWith('http://') || name.startsWith('https://');

bool _isTextName(String name) => _textExtensions.contains(_extensionOf(name));

String _textOf(Object? value) {
  if (value == null) return '';
  final text = value is String ? value : value.toString();
  return text == 'null' ? '' : text.trim();
}

int _intOf(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? 0;
  return 0;
}

String _idOf(Map<String, dynamic> map, String primary, String fallback) {
  final first = _textOf(map[primary]);
  return first.isNotEmpty ? first : _textOf(map[fallback]);
}

List<_AgentAccess> _agentsOf(Map<String, dynamic> map) {
  final out = <_AgentAccess>[];
  final ownerType = _textOf(map['owner_type']);
  final ownerId = _textOf(map['owner_agent_id']);
  if (ownerType == 'agent' || ownerId.isNotEmpty) {
    out.add(
      _AgentAccess(
        id: ownerId,
        name: _textOf(map['owner_agent_name']),
        iconUrl: _textOf(map['owner_agent_icon_url']),
        iconName: _textOf(map['owner_agent_icon_name']),
        color: _textOf(map['owner_agent_color']),
      ),
    );
  }
  final grants = map['agent_grants'];
  if (grants is List) {
    for (final item in grants) {
      if (item is! Map) continue;
      final grant = Map<String, dynamic>.from(item);
      out.add(
        _AgentAccess(
          id: _idOf(grant, 'agent_id', 'id'),
          name: _textOf(grant['agent_name']),
          iconUrl: _textOf(grant['agent_icon_url']),
          iconName: _textOf(grant['agent_icon_name']),
          color: _textOf(grant['agent_color']),
        ),
      );
    }
  }
  return out;
}

Color _agentColor(String raw) {
  var text = raw.trim();
  if (text.isEmpty) return folderTint(0);
  if (text.startsWith('#')) text = text.substring(1);
  if (text.length == 6) text = 'FF$text';
  if (text.length == 8) {
    final value = int.tryParse(text, radix: 16);
    if (value != null) return Color(value);
  }
  return folderTint(0);
}
