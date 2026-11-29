import 'dart:convert';
import 'package:dio/dio.dart' show DioMediaType, FormData, MultipartFile;
import 'package:flutter/foundation.dart';

import '../api/endpoints.dart';
import '../api/octop_client.dart';
import '../auth/enrollment.dart';

/// 连接状态：UI 顶部那个小圆点读的就是它。
enum LinkState { unknown, ok, fail, syncing }

class LinkInfo {
  const LinkInfo({
    this.state = LinkState.unknown,
    this.endpoint = OctopClient.defaultBaseUrl,
    this.message = '未连接',
    this.lastOkAtMillis = 0,
  });

  final LinkState state;
  final String endpoint;
  final String message;
  final int lastOkAtMillis;

  LinkInfo copyWith({
    LinkState? state,
    String? endpoint,
    String? message,
    int? lastOkAtMillis,
  }) => LinkInfo(
    state: state ?? this.state,
    endpoint: endpoint ?? this.endpoint,
    message: message ?? this.message,
    lastOkAtMillis: lastOkAtMillis ?? this.lastOkAtMillis,
  );
}

/// 激活失败时抛出，message 已经是用户能看懂的中文。
class SyncEnrollException implements Exception {
  const SyncEnrollException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 同步仓库。第一版只做「探活 + 拉任务」两件事，
/// 等 NAS 那边端点定了再往里补。UI 不直接碰 OctopClient。
///
/// Kotlin 侧是 `object SyncRepository`；Dart 侧用默认构造返回同一个单例，
/// 这样 `SyncRepository()` 与 `SyncRepository.instance` 都指向同一份状态。
class SyncRepository {
  SyncRepository._();

  factory SyncRepository() => instance;

  static final SyncRepository instance = SyncRepository._();

  final OctopClient _client = OctopClient(
    baseUrl: OctopClient.defaultBaseUrl,
    token: '',
  );

  /// 供后续 OctopApi / HubApi / KnowledgeV2Api 等全量接口层复用同一条鉴权与 401 通道。
  OctopClient get client => _client;

  final ValueNotifier<LinkInfo> _link = ValueNotifier<LinkInfo>(
    const LinkInfo(),
  );

  /// Kotlin 里是 `StateFlow<LinkInfo>`；这里用 [ValueNotifier] 承担同样的“当前值 + 变更通知”。
  ValueListenable<LinkInfo> get link => _link;

  void setEndpoint(String url, [String token = '']) {
    _client.updateEndpoint(url, token);
    _link.value = _link.value.copyWith(
      endpoint: url,
      state: LinkState.unknown,
      message: '待连接',
    );
  }

  Future<LinkInfo> check() async {
    _link.value = _link.value.copyWith(
      state: LinkState.syncing,
      message: '连接中…',
    );
    final res = await _client.request('GET', '/api/health');
    final LinkInfo next;
    if (res.ok) {
      next = LinkInfo(
        state: LinkState.ok,
        endpoint: _link.value.endpoint,
        message: '已连接',
        lastOkAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
    } else {
      final body = res.body.length > 80 ? res.body.substring(0, 80) : res.body;
      next = _link.value.copyWith(state: LinkState.fail, message: '连不上：$body');
    }
    _link.value = next;
    return next;
  }

  /// 拉 agent 列表；返回原始 JSON，解析留给上层（第一版先用演示数据兜底）。
  Future<String?> pullAgentsRaw() async {
    final res = await _client.request(
      'GET',
      '/api/agents?include_archived=true',
    );
    return res.ok ? res.body : null;
  }

  /// 头像/图片字节。失败返回 null，调用方退回矢量图标。
  Future<Uint8List?> imageBytes(String url) async {
    final full = _absoluteUrl(url);
    if (full.isEmpty) return null;
    final raw = await _client.bytes(full);
    return raw == null ? null : Uint8List.fromList(raw);
  }

  /// 下载知识库原文件等二进制内容（带 token）。
  ///
  /// 注：Kotlin 版支持 `auth = false` 走匿名下载；当前 OctopClient.bytes
  /// 固定带鉴权，没有匿名 GET 入口，所以这里先保持带鉴权。
  Future<Uint8List?> downloadBytes(String url, {bool auth = true}) async {
    final full = _absoluteUrl(url);
    if (full.isEmpty) return null;
    final raw = await _client.bytes(full);
    return raw == null ? null : Uint8List.fromList(raw);
  }

  /// 上传专家头像；成功返回 true。
  Future<bool> uploadAvatar(
    String agentId,
    Uint8List bytes,
    String mime,
  ) async {
    final ext = mime.contains('png')
        ? 'png'
        : mime.contains('webp')
        ? 'webp'
        : mime.contains('gif')
        ? 'gif'
        : 'jpg';
    final res = await _client.request(
      'POST',
      '/api/agents/$agentId/avatar',
      body: _multipart('file', bytes, 'avatar.$ext', mime),
    );
    return res.ok;
  }

  /// 审批：走本体的人工介入恢复接口（thread 粒度）。
  Future<bool> decide(
    String agentId,
    String threadId,
    bool allow, [
    String? note,
    int count = 1,
  ]) async {
    final Map<String, dynamic> one;
    if (allow) {
      one = <String, dynamic>{'type': 'approve'};
    } else if (note == null || note.trim().isEmpty) {
      one = <String, dynamic>{'type': 'reject'};
    } else {
      one = <String, dynamic>{'type': 'reject', 'message': note};
    }
    // decisions 条数必须等于这次暂停的 action_requests 条数，少一条服务端直接 400。
    final decisions = List<Map<String, dynamic>>.generate(
      count < 1 ? 1 : count,
      (_) => one,
    );
    final res = await _client.request(
      'POST',
      '/api/agents/$agentId/chat/hitl/resume',
      body: <String, dynamic>{'thread_id': threadId, 'decisions': decisions},
    );
    return res.ok;
  }

  /// 设备激活：用一次性 code + 设备签名换长期 app_key。
  ///
  /// 成功后把 app_key 装进 client，后续所有 HTTP/WS 都用它。
  /// 失败抛 [SyncEnrollException]，message 已经翻译成用户能看懂的中文。
  Future<EnrollResult> enroll(
    String endpoint,
    String code,
    String devicePubkey,
    String deviceSignature,
    DeviceInfo deviceInfo,
  ) async {
    final base = Endpoints.normalize(endpoint);
    _client.updateEndpoint(base, '');
    _link.value = _link.value.copyWith(
      endpoint: base,
      state: LinkState.unknown,
      message: '激活中…',
    );
    final res = await _client.request(
      'POST',
      Enrollment.enrollPath,
      body: Enrollment.buildEnrollBody(
        code: code,
        devicePubkey: devicePubkey,
        deviceSignature: deviceSignature,
        deviceInfo: deviceInfo,
      ),
    );
    if (!res.ok) {
      throw SyncEnrollException(
        Enrollment.enrollErrorMessage(res.code, res.body),
      );
    }
    final parsed = Enrollment.parseEnrollResponse(res.body);
    if (parsed == null) {
      throw const SyncEnrollException('NAS 返回的激活信息不完整，请升级服务端后重试');
    }
    _client.updateEndpoint(base, parsed.appKey);
    _link.value = _link.value.copyWith(
      endpoint: base,
      state: LinkState.unknown,
      message: '待连接',
    );
    return parsed;
  }

  void setEndpointAndToken(String url, String token) =>
      _client.updateEndpoint(url, token);

  /// app_key 失效回调（HTTP 401），由 App 层注册。
  /// 触发发生在网络请求的异步链路上，接的一方要自己切回 UI 线程。
  void Function()? get onKeyInvalid => _client.onKeyInvalid;

  set onKeyInvalid(void Function()? value) => _client.onKeyInvalid = value;

  // ── WS 地址与握手头 ─────────────────────────────────────

  String chatWsUrl(String agentId) =>
      '${_httpToWs(_client.baseUrl)}/api/agents/$agentId/chat/ws';

  String notifyWsUrl() => '${_httpToWs(_client.baseUrl)}/api/notifications/ws';

  String browserStreamWsUrl() =>
      '${_httpToWs(_client.baseUrl)}/api/browser-stream/ws'
      '?listen_only=0&width=1280&height=800';

  /// 对话流握手头（Authorization + PoP）；设备密钥不可用时抛异常。
  Future<Map<String, String>> chatWsHeaders(String agentId) =>
      _client.authHeaders(method: 'GET', urlOrPath: chatWsUrl(agentId));

  /// 全局通知握手头。
  Future<Map<String, String>> notifyWsHeaders() =>
      _client.authHeaders(method: 'GET', urlOrPath: notifyWsUrl());

  /// 浏览器实时画面握手头。
  Future<Map<String, String>> browserStreamWsHeaders() =>
      _client.authHeaders(method: 'GET', urlOrPath: browserStreamWsUrl());

  // ── 全量 JSON 获取 ──────────────────────────────────────

  Future<String?> agentsJson() async {
    final res = await _client.request(
      'GET',
      '/api/agents?include_archived=true',
    );
    return res.ok ? res.body : null;
  }

  /// 令牌自检：返回 /api/agents 的 HTTP 状态码。
  /// 网页登录抓到的 JWT 必须先过这一关，否则用户会被丢进一个空壳主界面
  /// ——之前就是 401 被 takeIf{it.ok} 静默吃成空列表，看起来像「没数据」。
  Future<int> probeAgents() async {
    final res = await _client.request(
      'GET',
      '/api/agents?include_archived=true',
    );
    return res.code;
  }

  Future<String?> threadsJson(String agentId) async {
    final res = await _client.request('GET', '/api/agents/$agentId/threads');
    return res.ok ? res.body : null;
  }

  Future<String?> historyJson(String agentId, String threadId) async {
    final res = await _client.request(
      'GET',
      '/api/agents/$agentId/threads/$threadId/history?limit=200&offset=0',
    );
    return res.ok ? res.body : null;
  }

  Future<String?> knowledgeJson() async {
    final res = await _client.request('GET', '/api/knowledge-bases');
    return res.ok ? res.body : null;
  }

  /// 关系簿：管家记得的人（「关于你」用）。
  Future<String?> relationsJson() async {
    final res = await _client.request('GET', '/api/relations?limit=50');
    return res.ok ? res.body : null;
  }

  /// 我的工单（「活」页）：只读列表 + 各阶段计数。
  Future<String?> ticketsJson() async {
    final res = await _client.request('GET', '/api/tickets?limit=100');
    return res.ok ? res.body : null;
  }

  /// 上传聊天附件，返回 {workspace_path, media_type, filename, access_url}。
  Future<String?> uploadChatAttachment(
    String agentId,
    Uint8List bytes,
    String filename,
    String mime,
  ) async {
    var safeName = filename.replaceAll('"', '_');
    if (safeName.trim().isEmpty) safeName = 'file';
    final res = await _client.request(
      'POST',
      '/api/agents/$agentId/upload',
      body: _multipart('file', bytes, safeName, mime),
    );
    return res.ok ? res.body : null;
  }

  /// 云端语音转写：只有网页端配好 STT 服务商才可用。
  Future<String?> transcribeVoice(
    Uint8List bytes,
    String filename,
    String mime,
  ) async {
    final res = await _client.request(
      'POST',
      '/api/voice/stt',
      body: _multipart('audio', bytes, filename, mime),
    );
    if (!res.ok) return null;
    try {
      final root = jsonDecode(res.body);
      if (root is Map) {
        final text = '${root['text'] ?? ''}'.trim();
        return text.isEmpty ? null : text;
      }
    } catch (_) {
      // 返回不是 JSON 就当转写失败，让调用方给提示
    }
    return null;
  }

  /// 云端语音能力：{stt, tts, stt_realtime}；没配置时 stt 为空。
  Future<Map<String, dynamic>?> voiceActive() async {
    final res = await _client.request('GET', '/api/voice/active');
    if (!res.ok) return null;
    try {
      final root = jsonDecode(res.body);
      if (root is Map) return Map<String, dynamic>.from(root);
    } catch (_) {
      // 忽略解析失败
    }
    return null;
  }

  /// 新建会话，返回 {thread_id, session_key}。
  Future<String?> createThreadJson(String agentId) async {
    final res = await _client.request(
      'POST',
      '/api/agents/$agentId/threads?rebind=true',
    );
    return res.ok ? res.body : null;
  }

  /// 我的日程（「任务」页）：未完成的在前，带截止时间。
  Future<String?> agendaJson() async {
    final res = await _client.request('GET', '/api/agenda?limit=200');
    return res.ok ? res.body : null;
  }

  Future<bool> addAgenda(
    String title, [
    int dueAt = 0,
    String note = '',
  ]) async {
    final res = await _client.request(
      'POST',
      '/api/agenda',
      body: <String, dynamic>{
        'title': title,
        'note': note,
        'due_at': dueAt,
        'assigned_by': 'user',
      },
    );
    return res.ok;
  }

  /// 恢复内置头像（删掉工作区里的 avatar.png）。
  Future<bool> deleteAvatar(String agentId) async {
    final res = await _client.request('DELETE', '/api/agents/$agentId/avatar');
    return res.ok;
  }

  Future<bool> setAgendaDone(String id, bool done) async {
    final res = await _client.request(
      'PATCH',
      '/api/agenda/$id',
      body: <String, dynamic>{'done': done},
    );
    return res.ok;
  }

  Future<String?> cronJson(String agentId) async {
    final res = await _client.request('GET', '/api/agents/$agentId/cron');
    return res.ok ? res.body : null;
  }

  Future<String?> agentJson(String agentId) async {
    final res = await _client.request('GET', '/api/agents/$agentId');
    return res.ok ? res.body : null;
  }

  /// 健康数据按天回传云端（POST /api/health-data/days），按 date upsert。
  /// body 形如 `{"days":[{date:"YYYY-MM-DD", steps:…}]}`，单次最多 400 条。
  Future<bool> pushHealthDays(List<Map<String, Object?>> days) async {
    if (days.isEmpty) return true;
    final res = await _client.request(
      'POST',
      '/api/health-data/days',
      body: <String, dynamic>{'days': days},
    );
    return res.ok;
  }

  /// 读回云端已存的健康日数据（调试用）；失败返回 null。
  Future<String?> healthDataDays({int days = 90}) async {
    final res = await _client.request(
      'GET',
      '/api/health-data/days?days=$days',
    );
    return res.ok ? res.body : null;
  }

  Future<String?> agentStatusJson(String agentId) async {
    final res = await _client.request('GET', '/api/agents/$agentId/status');
    return res.ok ? res.body : null;
  }

  Future<String?> memoryStatsJson(String agentId) async {
    final res = await _client.request(
      'GET',
      '/api/agents/$agentId/memory/stats/counts',
    );
    return res.ok ? res.body : null;
  }

  Future<String?> toolSettingsJson(String agentId) async {
    final res = await _client.request(
      'GET',
      '/api/agents/$agentId/tool-settings',
    );
    return res.ok ? res.body : null;
  }

  Future<String?> strongMemoryJson(String agentId) async {
    final res = await _client.request(
      'GET',
      '/api/agents/$agentId/memory/strong',
    );
    return res.ok ? res.body : null;
  }

  Future<String?> userProfileJson(String agentId) async {
    final res = await _client.request(
      'GET',
      '/api/agents/$agentId/memory/user',
    );
    return res.ok ? res.body : null;
  }

  // 注：Kotlin 里的 `api` / `hub` / `knowledgeV2` 是另外三个全量接口层类；
  // Dart 侧还没有对应文件，这里先暴露 client，等接口层移植时共用同一条通道。

  FormData _multipart(
    String field,
    Uint8List bytes,
    String filename,
    String mime,
  ) {
    DioMediaType? media;
    try {
      media = DioMediaType.parse(mime);
    } catch (_) {
      // 非法 mime 不阻断上传，与 Kotlin 直接写 Content-Type 的行为保持一致。
    }
    return FormData.fromMap(<String, dynamic>{
      field: MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: media,
      ),
    });
  }

  String _absoluteUrl(String raw) {
    final path = raw.trim();
    if (path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (path.startsWith('/')) return '${_client.baseUrl}$path';
    return '${_client.baseUrl}/$path';
  }

  String _httpToWs(String url) {
    if (url.startsWith('https://')) return 'wss://${url.substring(8)}';
    if (url.startsWith('http://')) return 'ws://${url.substring(7)}';
    return url;
  }
}
