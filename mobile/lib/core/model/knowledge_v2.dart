import 'dart:convert';

/// 知识库 v2 的数据模型 + 纯解析/请求体逻辑。
///
/// 解析和 UI 分开，是为了能在不碰 Android 的情况下验证
/// 后端契约（字段名、null、时间格式）和请求体形状。
class KnowledgeV2 {
  KnowledgeV2._();

  static const String deleteKeepFilesLabel = '删除库，保留原文件（推荐）';
  static const String deleteWithFilesLabel = '删除库和原文件';

  // ── 解析 ──────────────────────────────────────────────

  /// 取字符串并 trim；JSON null / 字面 "null" 折成空串。
  static String _text(Map<String, dynamic> o, String key) {
    if (!o.containsKey(key)) return '';
    final v = o[key];
    if (v == null) return '';
    final s = v is String ? v : _stringify(v);
    return s == 'null' ? '' : s.trim();
  }

  /// 时间戳统一显示成 MM-dd HH:mm；秒级数字自动转换，ISO 串截到分钟。
  static String _stamp(Object? v) {
    if (v == null) return '—';
    final raw = (v is String ? v : _stringify(v)).trim();
    if (raw.isEmpty || raw == 'null' || raw == '0') return '—';
    final asNumber = _toLongOrNull(raw);
    if (asNumber != null) {
      if (asNumber <= 0) return '—';
      try {
        final date = DateTime.fromMillisecondsSinceEpoch(asNumber * 1000);
        return '${_two(date.month)}-${_two(date.day)} '
            '${_two(date.hour)}:${_two(date.minute)}';
      } catch (_) {
        return '—';
      }
    }
    if (raw.length >= 16 && raw[4] == '-' && raw[7] == '-') {
      return raw.substring(0, 16).replaceAll('T', ' ');
    }
    return raw;
  }

  static Quota parseQuota(Map<String, dynamic>? o) {
    if (o == null) return const Quota();
    return Quota(
      mineUsed: _intOf(o, 'mine_used', 0),
      mineLimit: _intOf(o, 'mine_limit', 0),
      systemCount: _intOf(o, 'system_count', 0),
    );
  }

  static KbCollection parseCollection(Map<String, dynamic> o) {
    return KbCollection(
      id: _ifBlank(_text(o, 'collection_id'), _text(o, 'id')),
      name: _ifBlank(_text(o, 'name'), '未命名知识库'),
      description: _text(o, 'description'),
      kind: _text(o, 'kind'),
      state: _text(o, 'state'),
      isDefault: _boolOf(o, 'is_default', false),
      protected: _boolOf(o, 'protected', false),
      documentCount: _intOf(o, 'document_count', 0),
      createdAt: _stamp(o['created_at']),
      updatedAt: _stamp(o['updated_at']),
    );
  }

  static Overview? parseOverview(String body) {
    final o = _object(body);
    if (o == null) return null;
    final quota = parseQuota(_mapOf(o['quota']));
    final arr = _listOf(o['collections']);
    final list = <KbCollection>[];
    if (arr != null) {
      for (var i = 0; i < arr.length; i++) {
        final item = _mapOf(arr[i]);
        if (item == null) continue;
        final collection = parseCollection(item);
        if (collection.id.isNotBlank) list.add(collection);
      }
    }
    return Overview(quota: quota, collections: list);
  }

  static Node parseNode(Map<String, dynamic> o) {
    return Node(
      nodeId: _ifBlank(_text(o, 'node_id'), _text(o, 'id')),
      parentId: _ifBlankNull(_text(o, 'parent_id')),
      name: _ifBlank(_text(o, 'name'), '未命名文件夹'),
      kind: _text(o, 'kind'),
      sortOrder: _intOf(o, 'sort_order', 0),
    );
  }

  static Document parseDocument(Map<String, dynamic> o) {
    return Document(
      documentId: _ifBlank(_text(o, 'document_id'), _text(o, 'id')),
      title: _ifBlank(
        _text(o, 'title'),
        _ifBlank(_text(o, 'filename'), '未命名文件'),
      ),
      kind: _text(o, 'kind'),
      mime: _text(o, 'mime'),
      size: _longOf(o, 'size', 0),
      status: _text(o, 'status'),
      createdAt: _stamp(o['created_at']),
      updatedAt: _stamp(o['updated_at']),
      folderId: _ifBlankNull(_text(o, 'folder_id')),
    );
  }

  static Tree? parseTree(String body) {
    final o = _object(body);
    if (o == null) return null;
    final nodes = _listOf(o['nodes']);
    final docs = _listOf(o['documents']);
    final nodeList = <Node>[];
    if (nodes != null) {
      for (var i = 0; i < nodes.length; i++) {
        final item = _mapOf(nodes[i]);
        if (item == null) continue;
        final node = parseNode(item);
        if (node.nodeId.isNotBlank) nodeList.add(node);
      }
    }
    final docList = <Document>[];
    if (docs != null) {
      for (var i = 0; i < docs.length; i++) {
        final item = _mapOf(docs[i]);
        if (item == null) continue;
        final doc = parseDocument(item);
        if (doc.documentId.isNotBlank) docList.add(doc);
      }
    }
    return Tree(nodes: nodeList, documents: docList);
  }

  static List<SearchHit>? parseSearchHits(String body) {
    final o = _object(body);
    if (o == null) return null;
    final arr = _listOf(o['hits']);
    if (arr == null) return null;
    final out = <SearchHit>[];
    for (var i = 0; i < arr.length; i++) {
      final h = _mapOf(arr[i]);
      if (h == null) continue;
      final id = _text(h, 'document_id');
      if (id.isBlank) continue;
      out.add(
        SearchHit(
          documentId: id,
          title: _ifBlank(_text(h, 'title'), '未命名文件'),
          collectionId: _text(h, 'collection_id'),
          score: _doubleOf(h, 'score', 0.0),
          snippet: _text(h, 'snippet'),
          locator: _text(h, 'locator'),
        ),
      );
    }
    return out;
  }

  static List<RecycleItem>? parseRecycleItems(String body) {
    final o = _object(body);
    if (o == null) return null;
    final arr = _listOf(o['items']);
    if (arr == null) return null;
    final out = <RecycleItem>[];
    for (var i = 0; i < arr.length; i++) {
      final item = _mapOf(arr[i]);
      if (item == null) continue;
      final id = _text(item, 'recycle_id');
      if (id.isBlank) continue;
      out.add(
        RecycleItem(
          recycleId: id,
          objectType: _text(item, 'object_type'),
          objectId: _text(item, 'object_id'),
          name: _ifBlank(_text(item, 'name'), '未命名对象'),
          deletedAt: _stamp(item['deleted_at']),
          purgeAfter: _stamp(item['purge_after']),
        ),
      );
    }
    return out;
  }

  static Job? parseJob(String body) {
    final o = _object(body);
    if (o == null) return null;
    final id = _ifBlank(_text(o, 'job_id'), _text(o, 'id'));
    if (id.isBlank) return null;
    return Job(
      jobId: id,
      state: _text(o, 'state'),
      attempts: _intOf(o, 'attempts', 0),
      error: _text(o, 'error'),
    );
  }

  static UploadResult? parseUploadResult(String body) {
    final o = _object(body);
    if (o == null) return null;
    final doc = _mapOf(o['document']);
    final docId = doc != null
        ? _ifBlank(_text(doc, 'document_id'), _text(doc, 'id'))
        : _text(o, 'document_id');
    if (docId.isBlank) return null;
    return UploadResult(
      documentId: docId,
      jobId: _ifBlankNull(_text(o, 'job_id')),
    );
  }

  // ── 请求体 / query ────────────────────────────────────

  static String createCollectionBody(String name, String description) {
    final o = <String, dynamic>{'name': name.trim()};
    if (description.trim().isNotEmpty) {
      o['description'] = description.trim();
    }
    return jsonEncode(o);
  }

  static String patchCollectionBody({
    String? name,
    String? description,
    String? state,
  }) {
    final o = <String, dynamic>{};
    if (name != null) o['name'] = name.trim();
    if (description != null) o['description'] = description.trim();
    if (state != null) o['state'] = state;
    return jsonEncode(o);
  }

  /// 搜索 URL 的 query 部分。空 q 也保留，方便后端直接 400 暴露调用错误。
  static String searchQuery(String q, {String? collectionId, int limit = 20}) {
    final parts = <String>['q=${_enc(q)}'];
    if (collectionId != null && collectionId.isNotBlank) {
      parts.add('collection_id=${_enc(collectionId)}');
    }
    final bounded = limit < 1
        ? 1
        : limit > 100
        ? 100
        : limit;
    parts.add('limit=$bounded');
    return parts.join('&');
  }

  /// 上传文档时要一起提交的文本字段；空白值不发送，避免后端把空 title 当真。
  static List<(String, String)> uploadFields(String? title, String? folderId) {
    final out = <(String, String)>[];
    final trimmedTitle = title?.trim();
    if (trimmedTitle != null && trimmedTitle.isNotEmpty) {
      out.add(('title', trimmedTitle));
    }
    if (folderId != null && folderId.isNotBlank) {
      out.add(('folder_id', folderId));
    }
    return out;
  }

  static String deleteCollectionPath(String id, {bool deleteFiles = false}) {
    return '/api/knowledge-v2/collections/${_enc(id)}'
        '?delete_files=$deleteFiles';
  }

  static bool isReleased(String state) {
    return state.toLowerCase() == 'released';
  }

  /// 菜单文案与 PATCH state 目标值。released ↔ active 互为反向。
  static CollectionActions collectionActions(KbCollection c) {
    final released = isReleased(c.state);
    final editable = !c.isSystem && !c.protected;
    return CollectionActions(
      canRename: editable,
      canDelete: editable,
      canChangeState: !c.isDefault,
      stateLabel: released ? '恢复到知识库' : '释放知识库',
      stateTitle: released ? '恢复知识库' : '释放知识库',
      stateHint: released
          ? '「${c.name}」会重新出现在 App 里，原文件和索引保持不变。'
          : '「${c.name}」释放后 App 不再显示，原文件保留，可在设置里恢复。',
      nextState: released ? 'active' : 'released',
    );
  }

  /// 删除库的二次确认文案，带受影响文档数。
  static String deleteConfirmText(KbCollection c) {
    return '「${c.name}」里有 ${c.documentCount} 个文档。'
        '删除库后 App 里不再显示，请选择是否同时删除原文件。';
  }

  // ── 小工具 ────────────────────────────────────────────

  static bool isRootFolder(String? id) {
    return id == null || id.isBlank || id == 'root' || id == '0';
  }

  static bool sameFolder(String? a, String? b) {
    final ra = isRootFolder(a);
    final rb = isRootFolder(b);
    if (ra && rb) return true;
    return a == b;
  }

  /// 文档状态 → 人话。
  static String documentStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case '':
      case 'ready':
      case 'indexed':
      case 'done':
      case 'completed':
        return '已索引';
      case 'queued':
      case 'pending':
      case 'waiting':
        return '等待索引';
      case 'processing':
      case 'indexing':
      case 'running':
        return '索引中';
      case 'failed':
      case 'error':
        return '索引失败';
      default:
        return status;
    }
  }

  static bool documentStatusFailed(String status) {
    final s = status.toLowerCase();
    return s == 'failed' || s == 'error';
  }

  /// 文件大小 → 1.2 MB / 320 KB。
  static String fmtSize(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024.0 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024.0 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024.0).toStringAsFixed(0)} KB';
    }
    return '$bytes B';
  }

  static String _enc(String s) => Uri.encodeQueryComponent(s);

  // ── JSON 小工具 ───────────────────────────────────────

  static Map<String, dynamic>? _object(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      return _mapOf(decoded);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _mapOf(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static List<dynamic>? _listOf(Object? value) {
    return value is List ? value : null;
  }

  static String _stringify(Object value) {
    if (value is String) return value;
    if (value is Map || value is List) {
      try {
        return jsonEncode(value);
      } catch (_) {
        return value.toString();
      }
    }
    return value.toString();
  }

  static int _intOf(Map<String, dynamic> o, String key, int fallback) {
    final value = o[key];
    if (value is num) return value.toInt();
    if (value is String) {
      // 只认十进制，避免 Dart int.tryParse 额外接受 0x 前缀。
      return _decimalPattern.hasMatch(value)
          ? int.tryParse(value) ?? fallback
          : fallback;
    }
    return fallback;
  }

  static int _longOf(Map<String, dynamic> o, String key, int fallback) {
    return _intOf(o, key, fallback);
  }

  static double _doubleOf(Map<String, dynamic> o, String key, double fallback) {
    final value = o[key];
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  static bool _boolOf(Map<String, dynamic> o, String key, bool fallback) {
    final value = o[key];
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return fallback;
  }

  static String _ifBlank(String value, String fallback) {
    return value.trim().isEmpty ? fallback : value;
  }

  static String? _ifBlankNull(String value) {
    return value.trim().isEmpty ? null : value;
  }

  static int? _toLongOrNull(String raw) {
    if (!_decimalPattern.hasMatch(raw)) return null;
    final value = int.tryParse(raw);
    if (value == null) return null;
    if (value > 9223372036854775807 || value < -9223372036854775808) {
      return null;
    }
    return value;
  }

  static final RegExp _decimalPattern = RegExp(r'^[+-]?[0-9]+$');

  static String _two(int value) => value.toString().padLeft(2, '0');
}

extension _KnowledgeString on String {
  bool get isBlank => trim().isEmpty;

  bool get isNotBlank => !isBlank;
}

// ── 模型 ──────────────────────────────────────────────

class Quota {
  const Quota({this.mineUsed = 0, this.mineLimit = 0, this.systemCount = 0});

  final int mineUsed;
  final int mineLimit;
  final int systemCount;
}

class Overview {
  const Overview({required this.quota, required this.collections});

  final Quota quota;
  final List<KbCollection> collections;
}

class KbCollection {
  const KbCollection({
    required this.id,
    required this.name,
    required this.description,
    required this.kind,
    required this.state,
    required this.isDefault,
    required this.protected,
    required this.documentCount,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final String kind;
  final String state;
  final bool isDefault;
  final bool protected;
  final int documentCount;
  final String createdAt;
  final String updatedAt;

  /// 系统库由后端内置，用户不能改名/删除；kind 缺失或未知时用 protected/default 兜底。
  bool get isSystem {
    switch (kind.toLowerCase()) {
      case 'system':
      case 'builtin':
        return true;
      case 'mine':
      case 'user':
      case 'personal':
        return false;
      default:
        return protected || isDefault;
    }
  }

  bool get isReadOnly => protected && !isDefault;

  /// No 系统/我的 split; the default badge carries the only distinction.
  String get kindLabel => '';
}

/// 库卡片的操作菜单。
///
/// 受保护 / 系统库后端只接受 PATCH state，DELETE 会 403，
/// 所以菜单只保留「释放 / 恢复」，改名和删除都不显示。
/// 默认教程库固定存在，也不提供释放。
class CollectionActions {
  const CollectionActions({
    required this.canRename,
    required this.canDelete,
    required this.canChangeState,
    required this.stateLabel,
    required this.stateTitle,
    required this.stateHint,
    required this.nextState,
  });

  final bool canRename;
  final bool canDelete;
  final bool canChangeState;
  final String stateLabel;
  final String stateTitle;
  final String stateHint;
  final String nextState;
}

class Node {
  const Node({
    required this.nodeId,
    this.parentId,
    required this.name,
    required this.kind,
    required this.sortOrder,
  });

  final String nodeId;
  final String? parentId;
  final String name;
  final String kind;
  final int sortOrder;
}

class Document {
  const Document({
    required this.documentId,
    required this.title,
    required this.kind,
    required this.mime,
    required this.size,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.folderId,
  });

  final String documentId;
  final String title;
  final String kind;
  final String mime;
  final int size;
  final String status;
  final String createdAt;
  final String updatedAt;
  final String? folderId;
}

class Tree {
  const Tree({required this.nodes, required this.documents});

  final List<Node> nodes;
  final List<Document> documents;

  /// 某个文件夹下的直接子文件夹，按 sort_order 再按名称排序。
  List<Node> childFolders(String? parentId) {
    final out = nodes
        .where(
          (n) =>
              n.kind == 'folder' &&
              KnowledgeV2.sameFolder(n.parentId, parentId),
        )
        .toList();
    out.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      if (byOrder != 0) return byOrder;
      return a.name.compareTo(b.name);
    });
    return out;
  }

  /// 某个文件夹下的直接文档。
  List<Document> documentsIn(String? folderId) {
    return documents
        .where((d) => KnowledgeV2.sameFolder(d.folderId, folderId))
        .toList();
  }

  /// 从根到指定文件夹的路径，用于面包屑。
  List<Node> pathTo(String? folderId) {
    if (KnowledgeV2.isRootFolder(folderId)) return const [];
    final byId = <String, Node>{for (final n in nodes) n.nodeId: n};
    final out = <Node>[];
    var cursor = byId[folderId];
    var guard = 0;
    while (cursor != null && guard++ < 64) {
      out.insert(0, cursor);
      final parentId = cursor.parentId;
      cursor = parentId == null ? null : byId[parentId];
    }
    return out;
  }

  List<Document> get rootDocuments => documentsIn(null);

  List<Node> get rootFolders => childFolders(null);
}

class SearchHit {
  const SearchHit({
    required this.documentId,
    required this.title,
    required this.collectionId,
    required this.score,
    required this.snippet,
    required this.locator,
  });

  final String documentId;
  final String title;
  final String collectionId;
  final double score;
  final String snippet;
  final String locator;
}

class RecycleItem {
  const RecycleItem({
    required this.recycleId,
    required this.objectType,
    required this.objectId,
    required this.name,
    required this.deletedAt,
    required this.purgeAfter,
  });

  final String recycleId;
  final String objectType;
  final String objectId;
  final String name;
  final String deletedAt;
  final String purgeAfter;
}

class Job {
  const Job({
    required this.jobId,
    required this.state,
    required this.attempts,
    required this.error,
  });

  final String jobId;
  final String state;
  final int attempts;
  final String error;

  bool get isFailed {
    return const {
      'failed',
      'error',
      'errored',
      'cancelled',
      'canceled',
    }.contains(state.toLowerCase());
  }

  bool get isDone {
    return const {
      'done',
      'succeeded',
      'success',
      'completed',
      'complete',
      'ready',
      'indexed',
    }.contains(state.toLowerCase());
  }

  bool get isTerminal => isDone || isFailed;

  /// 后端状态 → 页面文案。未知状态原样显示，方便排查契约变更。
  String get label {
    switch (state.toLowerCase()) {
      case '':
      case 'queued':
      case 'pending':
      case 'waiting':
        return '排队中';
      case 'running':
      case 'processing':
      case 'indexing':
      case 'extracting':
        return '索引中';
      case 'done':
      case 'succeeded':
      case 'success':
      case 'completed':
      case 'complete':
      case 'ready':
      case 'indexed':
        return '已完成';
      case 'failed':
      case 'error':
      case 'errored':
        return '失败';
      case 'cancelled':
      case 'canceled':
        return '已取消';
      default:
        return state;
    }
  }
}

class UploadResult {
  const UploadResult({required this.documentId, this.jobId});

  final String documentId;
  final String? jobId;
}
