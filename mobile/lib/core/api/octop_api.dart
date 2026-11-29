// Octop 全量 HTTP 接口层（由 OctopApi.kt 1:1 迁移，方法数与路径逐条对齐）。
//
// 分组与 Kotlin 源保持一致：按 NAS 上 octop/api/routers 下的 .py 文件分节。
// 约定：
// - GET/DELETE 的 query 走 `_url`，值按 Kotlin URLEncoder 的语义转义；
// - POST/PUT/PATCH 的 body 为 `Map<String, Object?>`，空 Map 等价于 Kotlin 的
//   `JSONObject().takeIf { it.length() > 0 }`，即不发 body；
// - 路径变量按 Kotlin 原样直接插值（源里没有 encode 的地方这里也不补）；
// - 每节末尾保留 Kotlin 的 doc 注释，便于对照后端处理函数。
//
// 已知生成缺陷（照 Kotlin 原样保留，未修复）：
// 1. GET /api/plugins/market/{plugin_id}/ui/{file_path:path}
//    的 `{file_path:path}` 占位符未展开，原样作为字面量拼进 URL。
// 2. GET /api/plugins/{plugin_id}/ui/{file_path:path} 同上。
// 3. health.py / media_generation.py / voice.py 的路径在生成时丢了前缀，
//    多条请求落成 `/api/`（health、get/putMediaGenerationSettings、
//    adminList/CreateVoiceProvider）。
// 4. voice.py 的其余路径同样丢了 `/voice` 段：`/api/active`、`/api/presets`、
//    `/api/providers`、`/api/stt`、`/api/tts`、`/api/test-configuration`、
//    `/api/{provider_id}`、`/api/{provider_id}/test`。
// 5. 因上述丢前缀，`GET /api/presets` 同时出现在 media_generation 与 voice
//    两节（listMediaProviderPresets / listVoicePresets），`GET /api/` 出现三次。
// 6. `getPluginUiAsset` / `getMarketPluginUiAsset` 没有 file_path 参数，
//    即便服务端支持也无法定位资源。
//
// 本文件不做精简/合并：即使暂时没有调用方的方法也全部保留。

import 'octop_client.dart';

class OctopApi {
  OctopApi(this.c);

  final OctopClient c;

  // ══════════ acp.py ══════════
  /// GET /api/acp — get_global_acp_runners
  Future<OctopResponse> getGlobalAcpRunners([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/acp', query));

  /// PUT /api/acp — put_global_acp_runners
  Future<OctopResponse> putGlobalAcpRunners([
    Map<String, Object?> body = const {},
  ]) => c.request('PUT', '/api/acp', body: body.isEmpty ? null : body);

  /// POST /api/acp/ask — ask_acp_runner
  Future<OctopResponse> askAcpRunner([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/acp/ask', body: body.isEmpty ? null : body);

  /// POST /api/acp/install — install_acp_runner
  Future<OctopResponse> installAcpRunner([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/acp/install', body: body.isEmpty ? null : body);

  /// POST /api/acp/probe — probe_acp_runner
  Future<OctopResponse> probeAcpRunner([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/acp/probe', body: body.isEmpty ? null : body);

  /// GET /api/acp/{runner_name} — get_global_acp_runner
  Future<OctopResponse> getGlobalAcpRunner(
    String runnerName, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/acp/$runnerName', query));

  /// PUT /api/acp/{runner_name} — put_global_acp_runner
  Future<OctopResponse> putGlobalAcpRunner(
    String runnerName, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/acp/$runnerName',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/acp/{runner_name} — delete_global_acp_runner
  Future<OctopResponse> deleteGlobalAcpRunner(
    String runnerName, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/acp/$runnerName', query));

  /// GET /api/agents/{agent_id}/acp — get_acp_config
  Future<OctopResponse> getAcpConfig(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/acp', query));

  /// PUT /api/agents/{agent_id}/acp — put_acp_config
  Future<OctopResponse> putAcpConfig(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/acp',
    body: body.isEmpty ? null : body,
  );

  /// PUT /api/agents/{agent_id}/acp/tool — put_acp_tool_toggle
  Future<OctopResponse> putAcpToolToggle(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/acp/tool',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/acp/{runner_name} — get_acp_runner
  Future<OctopResponse> getAcpRunner(
    String agentId,
    String runnerName, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/acp/$runnerName', query));

  /// PUT /api/agents/{agent_id}/acp/{runner_name} — put_acp_runner
  Future<OctopResponse> putAcpRunner(
    String agentId,
    String runnerName, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/acp/$runnerName',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/agents/{agent_id}/acp/{runner_name} — delete_acp_runner
  Future<OctopResponse> deleteAcpRunner(
    String agentId,
    String runnerName, [
    Map<String, String> query = const {},
  ]) =>
      c.request('DELETE', _url('/api/agents/$agentId/acp/$runnerName', query));

  // ══════════ agent_files.py ══════════
  /// GET /api/agents/{agent_id}/heartbeat-config — get_heartbeat_config
  Future<OctopResponse> getHeartbeatConfig(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/heartbeat-config', query));

  /// PUT /api/agents/{agent_id}/heartbeat-config — put_heartbeat_config
  Future<OctopResponse> putHeartbeatConfig(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/heartbeat-config',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/daily — list_daily_memory
  Future<OctopResponse> listDailyMemory(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/memory/daily', query));

  /// GET /api/agents/{agent_id}/memory/daily/{filename} — read_daily_memory
  Future<OctopResponse> readDailyMemory(
    String agentId,
    String filename, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/daily/$filename', query),
  );

  /// DELETE /api/agents/{agent_id}/memory/daily/{filename} — delete_daily_memory
  Future<OctopResponse> deleteDailyMemory(
    String agentId,
    String filename, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/agents/$agentId/memory/daily/$filename', query),
  );

  /// POST /api/agents/{agent_id}/memory/manual-review — call
  Future<OctopResponse> agentsAgentIdMemoryManualReview(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/manual-review',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/manual-review — get_manual_memory_review
  Future<OctopResponse> getManualMemoryReview(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/manual-review', query),
  );

  /// GET /api/agents/{agent_id}/memory/strong — get_strong_memory
  Future<OctopResponse> getStrongMemory(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/memory/strong', query));

  /// PUT /api/agents/{agent_id}/memory/strong — put_strong_memory
  Future<OctopResponse> putStrongMemory(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/memory/strong',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/user — get_user_profile
  Future<OctopResponse> getUserProfile(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/memory/user', query));

  /// PUT /api/agents/{agent_id}/memory/user — put_user_profile
  Future<OctopResponse> putUserProfile(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/memory/user',
    body: body.isEmpty ? null : body,
  );

  // ══════════ agent_mcp.py ══════════
  /// POST /api/mcp/agents — agent_mcp_post
  Future<OctopResponse> agentMcpPost([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/mcp/agents', body: body.isEmpty ? null : body);

  /// GET /api/mcp/agents — agent_mcp_get
  Future<OctopResponse> agentMcpGet([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/mcp/agents', query));

  /// DELETE /api/mcp/agents — agent_mcp_delete
  Future<OctopResponse> agentMcpDelete([
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/mcp/agents', query));

  // ══════════ agent_tools.py ══════════
  /// GET /api/agents/{agent_id}/tool-settings — get_tool_settings
  Future<OctopResponse> getToolSettings(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/tool-settings', query));

  /// PUT /api/agents/{agent_id}/tool-settings — put_tool_settings
  Future<OctopResponse> putToolSettings(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/tool-settings',
    body: body.isEmpty ? null : body,
  );

  /// PATCH /api/agents/{agent_id}/tool-settings/{tool_name} — patch_tool_setting
  Future<OctopResponse> patchToolSetting(
    String agentId,
    String toolName, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/agents/$agentId/tool-settings/$toolName',
    body: body.isEmpty ? null : body,
  );

  // ══════════ agents.py ══════════
  /// GET /api/agents/home — home entry agent (root 生活管家)
  Future<OctopResponse> homeAgent() => c.request('GET', '/api/agents/home');

  /// GET /api/agents — list_agents
  Future<OctopResponse> listAgents([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/agents', query));

  /// POST /api/agents — create_agent
  Future<OctopResponse> createAgent([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/agents', body: body.isEmpty ? null : body);

  /// GET /api/agents/{agent_id} — get_agent
  Future<OctopResponse> getAgent(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId', query));

  /// PATCH /api/agents/{agent_id} — patch_agent
  Future<OctopResponse> patchAgent(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/agents/$agentId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/agents/{agent_id} — delete_agent
  Future<OctopResponse> deleteAgent(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/agents/$agentId', query));

  /// POST /api/agents/{agent_id}/avatar — upload_agent_avatar
  Future<OctopResponse> uploadAgentAvatar(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/avatar',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/avatar — get_agent_avatar
  Future<OctopResponse> getAgentAvatar(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/avatar', query));

  /// DELETE /api/agents/{agent_id}/avatar — delete_agent_avatar
  Future<OctopResponse> deleteAgentAvatar(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/agents/$agentId/avatar', query));

  /// POST /api/agents/{agent_id}/read — mark_agent_read
  Future<OctopResponse> markAgentRead(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/read',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/reload — reload_agent
  Future<OctopResponse> reloadAgent(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/reload',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/start — start_agent
  Future<OctopResponse> startAgent(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/start',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/status — agent_status
  Future<OctopResponse> agentStatus(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/status', query));

  /// POST /api/agents/{agent_id}/stop — stop_agent
  Future<OctopResponse> stopAgent(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/stop',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/tree?include_archived=false — 当前用户的根—worker 树
  Future<OctopResponse> agentTree([bool includeArchived = false]) => c.request(
    'GET',
    _url('/api/agents/tree', {'include_archived': includeArchived.toString()}),
  );

  /// GET /api/agents/{agent_id}/children — 某个根的直接 worker
  Future<OctopResponse> agentChildren(String agentId) =>
      c.request('GET', '/api/agents/$agentId/children');

  /// POST /api/agents/{agent_id}/archive — 归档 worker
  Future<OctopResponse> archiveAgent(String agentId) =>
      c.request('POST', '/api/agents/$agentId/archive');

  /// POST /api/agents/{agent_id}/restore — 恢复已归档 worker
  Future<OctopResponse> restoreAgent(String agentId) =>
      c.request('POST', '/api/agents/$agentId/restore');

  // ══════════ workers.py ══════════
  /// GET /api/workers/templates — 领域 worker 模板
  Future<OctopResponse> workerTemplates() =>
      c.request('GET', '/api/workers/templates');

  /// POST /api/workers/from-template — 从模板创建领域 worker
  Future<OctopResponse> createWorkerFromTemplate(
    String templateId, [
    String? name,
  ]) {
    final body = <String, Object?>{'template_id': templateId, 'confirm': true};
    if (name != null && name.trim().isNotEmpty) {
      body['name'] = name.trim();
    }
    return c.request('POST', '/api/workers/from-template', body: body);
  }

  // ══════════ auth.py ══════════
  /// GET /api/captcha — get_captcha
  Future<OctopResponse> getCaptcha([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/captcha', query));

  /// POST /api/change-password — change_password
  Future<OctopResponse> changePassword([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/change-password',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/login — login
  Future<OctopResponse> login([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/login', body: body.isEmpty ? null : body);

  /// POST /api/logout — logout
  Future<OctopResponse> logout([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/logout', body: body.isEmpty ? null : body);

  /// GET /api/me — me
  Future<OctopResponse> me([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/me', query));

  /// PATCH /api/me — update_me
  Future<OctopResponse> updateMe([Map<String, Object?> body = const {}]) =>
      c.request('PATCH', '/api/me', body: body.isEmpty ? null : body);

  /// POST /api/me/avatar — upload_my_avatar
  Future<OctopResponse> uploadMyAvatar([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/me/avatar', body: body.isEmpty ? null : body);

  /// DELETE /api/me/avatar — delete_my_avatar
  Future<OctopResponse> deleteMyAvatar([
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/me/avatar', query));

  // ══════════ bridge.py ══════════
  /// GET /api/bridge/connections — list_connections
  Future<OctopResponse> listConnections([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/bridge/connections', query));

  /// POST /api/bridge/connections — create_connection
  Future<OctopResponse> createConnection([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/bridge/connections',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/bridge/connections/{connection_id} — get_connection
  Future<OctopResponse> getConnection(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/bridge/connections/$connectionId', query));

  /// PATCH /api/bridge/connections/{connection_id} — patch_connection
  Future<OctopResponse> patchConnection(
    String connectionId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/bridge/connections/$connectionId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/bridge/connections/{connection_id} — delete_connection
  Future<OctopResponse> deleteConnection(
    String connectionId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('DELETE', _url('/api/bridge/connections/$connectionId', query));

  /// GET /api/bridge/connections/{connection_id}/agents — list_remote_agents
  Future<OctopResponse> listRemoteAgents(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/bridge/connections/$connectionId/agents', query),
  );

  /// POST /api/bridge/connections/{connection_id}/avatar — upload_bridge_avatar
  Future<OctopResponse> uploadBridgeAvatar(
    String connectionId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/bridge/connections/$connectionId/avatar',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/bridge/connections/{connection_id}/avatar — get_bridge_avatar
  Future<OctopResponse> getBridgeAvatar(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/bridge/connections/$connectionId/avatar', query),
  );

  /// DELETE /api/bridge/connections/{connection_id}/avatar — delete_bridge_avatar
  Future<OctopResponse> deleteBridgeAvatar(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/bridge/connections/$connectionId/avatar', query),
  );

  /// GET /api/bridge/connections/{connection_id}/browser/env-status — get_remote_browser_env_status
  Future<OctopResponse> getRemoteBrowserEnvStatus(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/bridge/connections/$connectionId/browser/env-status', query),
  );

  /// GET /api/bridge/connections/{connection_id}/browser/harness-sessions — get_remote_browser_sessions
  Future<OctopResponse> getRemoteBrowserSessions(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url(
      '/api/bridge/connections/$connectionId/browser/harness-sessions',
      query,
    ),
  );

  /// POST /api/bridge/connections/{connection_id}/browser/sessions/{session_id}/handoff — post_remote_browser_handoff
  Future<OctopResponse> postRemoteBrowserHandoff(
    String connectionId,
    String sessionId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/bridge/connections/$connectionId/browser/sessions/$sessionId/handoff',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/bridge/connections/{connection_id}/connect — connect_connection
  Future<OctopResponse> connectConnection(
    String connectionId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/bridge/connections/$connectionId/connect',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/bridge/connections/{connection_id}/disconnect — disconnect_connection
  Future<OctopResponse> disconnectConnection(
    String connectionId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/bridge/connections/$connectionId/disconnect',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/bridge/connections/{connection_id}/knowledge-bases — list_remote_knowledge_bases
  Future<OctopResponse> listRemoteKnowledgeBases(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/bridge/connections/$connectionId/knowledge-bases', query),
  );

  /// GET /api/bridge/connections/{connection_id}/knowledge-bases/capability — get_remote_knowledge_capability
  Future<OctopResponse> getRemoteKnowledgeCapability(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url(
      '/api/bridge/connections/$connectionId/knowledge-bases/capability',
      query,
    ),
  );

  /// POST /api/bridge/connections/{connection_id}/probe — probe_connection
  Future<OctopResponse> probeConnection(
    String connectionId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/bridge/connections/$connectionId/probe',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/bridge/connections/{connection_id}/providers/active-model — get_remote_active_model
  Future<OctopResponse> getRemoteActiveModel(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/bridge/connections/$connectionId/providers/active-model', query),
  );

  /// GET /api/bridge/connections/{connection_id}/providers/resolved — list_remote_resolved_models
  Future<OctopResponse> listRemoteResolvedModels(
    String connectionId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/bridge/connections/$connectionId/providers/resolved', query),
  );

  /// POST /api/bridge/probe — probe_peer
  Future<OctopResponse> probePeer([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/bridge/probe', body: body.isEmpty ? null : body);

  // ══════════ channels.py ══════════
  /// GET /api/agents/{agent_id}/channels — list_channels
  Future<OctopResponse> listChannels(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/channels', query));

  /// POST /api/agents/{agent_id}/channels — create_channel
  Future<OctopResponse> createChannel(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/dingtalk/qrcode/generate — dingtalk_qrcode_generate
  Future<OctopResponse> dingtalkQrcodeGenerate(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/dingtalk/qrcode/generate',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/dingtalk/qrcode/poll — dingtalk_qrcode_poll
  Future<OctopResponse> dingtalkQrcodePoll(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/dingtalk/qrcode/poll',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/feishu/bot-creator/poll — feishu_bot_creator_poll
  Future<OctopResponse> feishuBotCreatorPoll(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/feishu/bot-creator/poll',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/feishu/bot-creator/start — feishu_bot_creator_start
  Future<OctopResponse> feishuBotCreatorStart(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/feishu/bot-creator/start',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/feishu/bot-creator/stop — feishu_bot_creator_stop
  Future<OctopResponse> feishuBotCreatorStop(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/feishu/bot-creator/stop',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/probe — probe_channel_config
  Future<OctopResponse> probeChannelConfig(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/probe',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/qq/qrcode/generate — qq_qrcode_generate
  Future<OctopResponse> qqQrcodeGenerate(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/qq/qrcode/generate',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/qq/qrcode/poll — qq_qrcode_poll
  Future<OctopResponse> qqQrcodePoll(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/qq/qrcode/poll',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/wecom/qrcode/generate — wecom_qrcode_generate
  Future<OctopResponse> wecomQrcodeGenerate(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/wecom/qrcode/generate',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/wecom/qrcode/poll — wecom_qrcode_poll
  Future<OctopResponse> wecomQrcodePoll(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/wecom/qrcode/poll',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/weixin/qrcode/generate — weixin_qrcode_generate
  Future<OctopResponse> weixinQrcodeGenerate(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/weixin/qrcode/generate',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/weixin/qrcode/poll — weixin_qrcode_poll
  Future<OctopResponse> weixinQrcodePoll(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/weixin/qrcode/poll',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/yuanbao/bot-creator/poll — yuanbao_bot_creator_poll
  Future<OctopResponse> yuanbaoBotCreatorPoll(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/yuanbao/bot-creator/poll',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/yuanbao/bot-creator/start — yuanbao_bot_creator_start
  Future<OctopResponse> yuanbaoBotCreatorStart(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/yuanbao/bot-creator/start',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/channels/yuanbao/bot-creator/stop — yuanbao_bot_creator_stop
  Future<OctopResponse> yuanbaoBotCreatorStop(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/yuanbao/bot-creator/stop',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/channels/{channel_id} — get_channel
  Future<OctopResponse> getChannel(
    String agentId,
    String channelId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/agents/$agentId/channels/$channelId', query));

  /// PATCH /api/agents/{agent_id}/channels/{channel_id} — patch_channel
  Future<OctopResponse> patchChannel(
    String agentId,
    String channelId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/agents/$agentId/channels/$channelId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/agents/{agent_id}/channels/{channel_id} — delete_channel
  Future<OctopResponse> deleteChannel(
    String agentId,
    String channelId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/agents/$agentId/channels/$channelId', query),
  );

  /// POST /api/agents/{agent_id}/channels/{channel_id}/test — test_channel
  Future<OctopResponse> testChannel(
    String agentId,
    String channelId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/channels/$channelId/test',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/channels/plugin-kinds — list_plugin_channel_kinds
  Future<OctopResponse> listPluginChannelKinds([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/channels/plugin-kinds', query));

  // ══════════ chat/history.py ══════════
  /// POST /api/agents/{agent_id}/history-migration/start — start_history_migration
  Future<OctopResponse> startHistoryMigration(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/history-migration/start',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/history-migration/status — get_history_migration_status
  Future<OctopResponse> getHistoryMigrationStatus(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/history-migration/status', query),
  );

  /// PATCH /api/agents/{agent_id}/session — rebind_session
  Future<OctopResponse> rebindSession(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/agents/$agentId/session',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/threads — list_threads
  Future<OctopResponse> listThreads(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/threads', query));

  /// POST /api/agents/{agent_id}/threads — create_thread
  Future<OctopResponse> createThread(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/threads',
    body: body.isEmpty ? null : body,
  );

  /// PATCH /api/agents/{agent_id}/threads/{thread_id} — patch_thread
  Future<OctopResponse> patchThread(
    String agentId,
    String threadId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/agents/$agentId/threads/$threadId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/agents/{agent_id}/threads/{thread_id} — delete_thread
  Future<OctopResponse> deleteThread(
    String agentId,
    String threadId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/agents/$agentId/threads/$threadId', query),
  );

  /// POST /api/agents/{agent_id}/threads/{thread_id}/cancel — cancel_thread_turn
  Future<OctopResponse> cancelThreadTurn(
    String agentId,
    String threadId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/threads/$threadId/cancel',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/threads/{thread_id}/context-usage — get_thread_context_usage
  Future<OctopResponse> getThreadContextUsage(
    String agentId,
    String threadId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/threads/$threadId/context-usage', query),
  );

  /// POST /api/agents/{agent_id}/threads/{thread_id}/fork — fork_thread
  Future<OctopResponse> forkThread(
    String agentId,
    String threadId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/threads/$threadId/fork',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/threads/{thread_id}/history — get_thread_history
  Future<OctopResponse> getThreadHistory(
    String agentId,
    String threadId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/threads/$threadId/history', query),
  );

  /// POST /api/agents/{agent_id}/threads/{thread_id}/read — mark_thread_read
  Future<OctopResponse> markThreadRead(
    String agentId,
    String threadId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/threads/$threadId/read',
    body: body.isEmpty ? null : body,
  );

  // ══════════ chat/routes.py ══════════
  /// POST /api/agents/{agent_id}/chat/hitl/resume — resume_hitl
  Future<OctopResponse> resumeHitl(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/chat/hitl/resume',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/chat/polish — polish_prompt
  Future<OctopResponse> polishPrompt(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/chat/polish',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/chat/welcome — get_chat_welcome
  Future<OctopResponse> getChatWelcome(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/chat/welcome', query));

  // ══════════ chat/trajectory.py ══════════
  /// GET /api/agents/{agent_id}/threads/{thread_id}/trajectory — get_thread_trajectory
  Future<OctopResponse> getThreadTrajectory(
    String agentId,
    String threadId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/threads/$threadId/trajectory', query),
  );

  /// GET /api/agents/{agent_id}/threads/{thread_id}/trajectory/events/{event_id} — get_trajectory_event
  Future<OctopResponse> getTrajectoryEvent(
    String agentId,
    String threadId,
    String eventId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url(
      '/api/agents/$agentId/threads/$threadId/trajectory/events/$eventId',
      query,
    ),
  );

  /// GET /api/agents/{agent_id}/threads/{thread_id}/trajectory/export — export_thread_trajectory
  Future<OctopResponse> exportThreadTrajectory(
    String agentId,
    String threadId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/threads/$threadId/trajectory/export', query),
  );

  /// GET /api/agents/{agent_id}/threads/{thread_id}/trajectory/metrics — get_trajectory_metrics
  Future<OctopResponse> getTrajectoryMetrics(
    String agentId,
    String threadId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/threads/$threadId/trajectory/metrics', query),
  );

  /// GET /api/agents/{agent_id}/threads/{thread_id}/trajectory/stream — stream_thread_trajectory
  Future<OctopResponse> streamThreadTrajectory(
    String agentId,
    String threadId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/threads/$threadId/trajectory/stream', query),
  );

  // ══════════ connectors.py ══════════
  /// GET /api/connector-instances — list_instances
  Future<OctopResponse> listInstances([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/connector-instances', query));

  /// POST /api/connector-instances — create_instance
  Future<OctopResponse> createInstance([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/connector-instances/{instance_id} — get_instance
  Future<OctopResponse> getInstance(
    String instanceId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/connector-instances/$instanceId', query));

  /// PATCH /api/connector-instances/{instance_id} — patch_instance
  Future<OctopResponse> patchInstance(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/connector-instances/$instanceId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/connector-instances/{instance_id} — delete_instance
  Future<OctopResponse> deleteInstance(
    String instanceId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('DELETE', _url('/api/connector-instances/$instanceId', query));

  /// POST /api/connector-instances/{instance_id}/agently-auth/logout — agently_auth_logout
  Future<OctopResponse> agentlyAuthLogout(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances/$instanceId/agently-auth/logout',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connector-instances/{instance_id}/agently-auth/refresh — agently_auth_refresh
  Future<OctopResponse> agentlyAuthRefresh(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances/$instanceId/agently-auth/refresh',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connector-instances/{instance_id}/agently-auth/start — agently_auth_start
  Future<OctopResponse> agentlyAuthStart(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances/$instanceId/agently-auth/start',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/connector-instances/{instance_id}/agently-auth/status — agently_auth_status
  Future<OctopResponse> agentlyAuthStatus(
    String instanceId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/connector-instances/$instanceId/agently-auth/status', query),
  );

  /// POST /api/connector-instances/{instance_id}/feishu-user-auth/complete — feishu_cli_user_auth_complete_instance
  Future<OctopResponse> feishuCliUserAuthCompleteInstance(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances/$instanceId/feishu-user-auth/complete',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connector-instances/{instance_id}/feishu-user-auth/start — feishu_cli_user_auth_start_instance
  Future<OctopResponse> feishuCliUserAuthStartInstance(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances/$instanceId/feishu-user-auth/start',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connector-instances/{instance_id}/refresh — refresh_instance
  Future<OctopResponse> refreshInstance(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances/$instanceId/refresh',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connector-instances/{instance_id}/test — test_instance
  Future<OctopResponse> testInstance(
    String instanceId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connector-instances/$instanceId/test',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/connectors/auth/{kind}/authorize-url — auth_authorize_url
  Future<OctopResponse> authAuthorizeUrl(
    String kind, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/connectors/auth/$kind/authorize-url', query));

  /// POST /api/connectors/auth/{kind}/exchange-code — auth_exchange_code
  Future<OctopResponse> authExchangeCode(
    String kind, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connectors/auth/$kind/exchange-code',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/connectors/auth/{kind}/info — auth_info
  Future<OctopResponse> authInfo(
    String kind, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/connectors/auth/$kind/info', query));

  /// GET /api/connectors/catalog — get_catalog
  Future<OctopResponse> getCatalog([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/connectors/catalog', query));

  /// GET /api/connectors/custom-mcp — get_custom_mcp
  Future<OctopResponse> getCustomMcp([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/connectors/custom-mcp', query));

  /// PUT /api/connectors/custom-mcp — put_custom_mcp
  Future<OctopResponse> putCustomMcp([Map<String, Object?> body = const {}]) =>
      c.request(
        'PUT',
        '/api/connectors/custom-mcp',
        body: body.isEmpty ? null : body,
      );

  /// PATCH /api/connectors/custom-mcp/servers/{server_name} — patch_custom_mcp_server
  Future<OctopResponse> patchCustomMcpServer(
    String serverName, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/connectors/custom-mcp/servers/$serverName',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connectors/custom-mcp/test — test_custom_mcp
  Future<OctopResponse> testCustomMcp([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/connectors/custom-mcp/test',
        body: body.isEmpty ? null : body,
      );

  /// POST /api/connectors/feishu-cli/user-auth/complete — feishu_cli_user_auth_complete
  Future<OctopResponse> feishuCliUserAuthComplete([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connectors/feishu-cli/user-auth/complete',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connectors/feishu-cli/user-auth/start — feishu_cli_user_auth_start
  Future<OctopResponse> feishuCliUserAuthStart([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connectors/feishu-cli/user-auth/start',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/connectors/oauth/callback — oauth_callback
  Future<OctopResponse> oauthCallback([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/connectors/oauth/callback', query));

  /// GET /api/connectors/oauth/pending/{state_id} — oauth_pending
  Future<OctopResponse> oauthPending(
    String stateId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/connectors/oauth/pending/$stateId', query));

  /// POST /api/connectors/oauth/start — oauth_start_unified
  Future<OctopResponse> oauthStartUnified([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connectors/oauth/start',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connectors/oauth/{kind}/start — oauth_start_legacy
  Future<OctopResponse> oauthStartLegacy(
    String kind, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connectors/oauth/$kind/start',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/connectors/test-credentials — test_credentials
  Future<OctopResponse> testCredentials([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connectors/test-credentials',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/connectors/weknora/detect-local — detect_weknora_on_octop_host
  Future<OctopResponse> detectWeknoraOnOctopHost([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/connectors/weknora/detect-local', query));

  /// GET /api/connectors/{kind}/cli-status — connector_cli_status
  Future<OctopResponse> connectorCliStatus(
    String kind, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/connectors/$kind/cli-status', query));

  /// POST /api/connectors/{kind}/install-cli — connector_install_cli
  Future<OctopResponse> connectorInstallCli(
    String kind, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/connectors/$kind/install-cli',
    body: body.isEmpty ? null : body,
  );

  // ══════════ cron.py ══════════
  /// GET /api/agents/{agent_id}/cron — list_cron
  Future<OctopResponse> listCron(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/cron', query));

  /// POST /api/agents/{agent_id}/cron — create_cron
  Future<OctopResponse> createCron(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/cron',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/cron/examples — cron_examples
  Future<OctopResponse> cronExamples(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/cron/examples', query));

  /// GET /api/agents/{agent_id}/cron/{cron_id} — get_cron
  Future<OctopResponse> getCron(
    String agentId,
    String cronId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/cron/$cronId', query));

  /// PATCH /api/agents/{agent_id}/cron/{cron_id} — patch_cron
  Future<OctopResponse> patchCron(
    String agentId,
    String cronId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/agents/$agentId/cron/$cronId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/agents/{agent_id}/cron/{cron_id} — delete_cron
  Future<OctopResponse> deleteCron(
    String agentId,
    String cronId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/agents/$agentId/cron/$cronId', query));

  /// POST /api/agents/{agent_id}/cron/{cron_id}/run-now — run_now
  Future<OctopResponse> runNow(
    String agentId,
    String cronId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/cron/$cronId/run-now',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/cron/settings — cron_settings
  Future<OctopResponse> cronSettings([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/cron/settings', query));

  // ══════════ decision.py ══════════
  /// GET /api/settings/decision — get_decision_settings
  Future<OctopResponse> getDecisionSettings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/settings/decision', query));

  /// PUT /api/settings/decision — put_decision_settings
  Future<OctopResponse> putDecisionSettings([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/settings/decision',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/settings/decision/laya — get_laya_status
  Future<OctopResponse> getLayaStatus([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/settings/decision/laya', query));

  /// POST /api/settings/decision/laya/install — install_laya
  Future<OctopResponse> installLaya([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/settings/decision/laya/install',
        body: body.isEmpty ? null : body,
      );

  /// POST /api/settings/decision/laya/start — start_laya
  Future<OctopResponse> startLaya([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/settings/decision/laya/start',
        body: body.isEmpty ? null : body,
      );

  /// POST /api/settings/decision/laya/stop — stop_laya
  Future<OctopResponse> stopLaya([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/settings/decision/laya/stop',
        body: body.isEmpty ? null : body,
      );

  /// POST /api/settings/decision/test — test_decision_settings
  Future<OctopResponse> testDecisionSettings([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/settings/decision/test',
    body: body.isEmpty ? null : body,
  );

  // ══════════ experts.py ══════════
  /// POST /api/octop-published-/agents/from-expert/{expert_id} — create_agent_from_expert
  Future<OctopResponse> createAgentFromExpert(
    String expertId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/octop-published-/agents/from-expert/$expertId',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/octop-published-/agents/{agent_id}/publish-expert — publish_agent_expert
  Future<OctopResponse> publishAgentExpert(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/octop-published-/agents/$agentId/publish-expert',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/octop-published-/experts — list_experts
  Future<OctopResponse> listExperts([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/octop-published-/experts', query));

  /// GET /api/octop-published-/experts/hub — list_expert_hub
  Future<OctopResponse> listExpertHub([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/octop-published-/experts/hub', query));

  /// GET /api/octop-published-/experts/hub/{slug} — get_expert_hub_item
  Future<OctopResponse> getExpertHubItem(
    String slug, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/octop-published-/experts/hub/$slug', query));

  /// POST /api/octop-published-/experts/hub/{slug}/install — install_expert_hub_item
  Future<OctopResponse> installExpertHubItem(
    String slug, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/octop-published-/experts/hub/$slug/install',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/octop-published-/experts/published — list_published_experts
  Future<OctopResponse> listPublishedExperts([
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/octop-published-/experts/published', query));

  /// GET /api/octop-published-/experts/published/{expert_id} — get_published_expert
  Future<OctopResponse> getPublishedExpert(
    String expertId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/octop-published-/experts/published/$expertId', query),
  );

  /// DELETE /api/octop-published-/experts/published/{expert_id} — unpublish_expert
  Future<OctopResponse> unpublishExpert(
    String expertId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/octop-published-/experts/published/$expertId', query),
  );

  /// GET /api/octop-published-/experts/published/{expert_id}/avatar — get_published_expert_avatar
  Future<OctopResponse> getPublishedExpertAvatar(
    String expertId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/octop-published-/experts/published/$expertId/avatar', query),
  );

  /// POST /api/octop-published-/experts/published/{expert_id}/install — install_published_expert
  Future<OctopResponse> installPublishedExpert(
    String expertId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/octop-published-/experts/published/$expertId/install',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/octop-published-/experts/published/{expert_id}/refresh — refresh_published_expert
  Future<OctopResponse> refreshPublishedExpert(
    String expertId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/octop-published-/experts/published/$expertId/refresh',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/octop-published-/experts/{expert_id} — get_expert
  Future<OctopResponse> getExpert(
    String expertId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/octop-published-/experts/$expertId', query));

  // ══════════ filesystem.py ══════════
  /// GET /api/defaults — filesystem_defaults
  Future<OctopResponse> filesystemDefaults([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/defaults', query));

  /// GET /api/dirs — list_host_dirs
  Future<OctopResponse> listHostDirs([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/dirs', query));

  /// GET /api/docker-status — get_docker_status
  Future<OctopResponse> getDockerStatus([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/docker-status', query));

  /// POST /api/ensure-bwrap — ensure_bwrap
  Future<OctopResponse> ensureBwrap([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/ensure-bwrap', body: body.isEmpty ? null : body);

  /// POST /api/ensure-docker — post_ensure_docker
  Future<OctopResponse> postEnsureDocker([
    Map<String, Object?> body = const {},
  ]) =>
      c.request('POST', '/api/ensure-docker', body: body.isEmpty ? null : body);

  /// POST /api/mkdir — mkdir_host_dir
  Future<OctopResponse> mkdirHostDir([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/mkdir', body: body.isEmpty ? null : body);

  /// POST /api/probe — probe_host_dir
  Future<OctopResponse> probeHostDir([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/probe', body: body.isEmpty ? null : body);

  /// POST /api/rename — rename_host_directory
  Future<OctopResponse> renameHostDirectory([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/rename', body: body.isEmpty ? null : body);

  /// GET /api/roots — filesystem_roots
  Future<OctopResponse> filesystemRoots([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/roots', query));

  // ══════════ health.py ══════════
  /// GET /api/ — health
  Future<OctopResponse> health([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/', query));

  // ══════════ knowledge_bases.py ══════════
  /// GET /api/knowledge-bases — list_bases
  Future<OctopResponse> listBases([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/knowledge-bases', query));

  /// POST /api/knowledge-bases — create_base
  Future<OctopResponse> createBase([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/knowledge-bases',
        body: body.isEmpty ? null : body,
      );

  /// GET /api/knowledge-bases/capability — capability
  Future<OctopResponse> capability([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/knowledge-bases/capability', query));

  /// GET /api/knowledge-bases/default-open — default_open_bases
  Future<OctopResponse> defaultOpenBases([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/knowledge-bases/default-open', query));

  /// GET /api/knowledge-bases/embedding-options — embedding_options
  Future<OctopResponse> embeddingOptions([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/knowledge-bases/embedding-options', query));

  /// PUT /api/knowledge-bases/feature — put_feature
  Future<OctopResponse> putFeature([Map<String, Object?> body = const {}]) =>
      c.request(
        'PUT',
        '/api/knowledge-bases/feature',
        body: body.isEmpty ? null : body,
      );

  /// GET /api/knowledge-bases/graph-options — graph_options
  Future<OctopResponse> graphOptions([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/knowledge-bases/graph-options', query));

  /// GET /api/knowledge-bases/ocr-options — ocr_options
  Future<OctopResponse> ocrOptions([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/knowledge-bases/ocr-options', query));

  /// POST /api/knowledge-bases/onnx-activate — activate_onnx_service
  Future<OctopResponse> activateOnnxService([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/onnx-activate',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/knowledge-bases/onnx-download — start_onnx_download
  Future<OctopResponse> startOnnxDownload([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/onnx-download',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/knowledge-bases/onnx-download-status — onnx_download_status
  Future<OctopResponse> onnxDownloadStatus([
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/knowledge-bases/onnx-download-status', query),
  );

  /// POST /api/knowledge-bases/onnx-test — test_onnx_model
  Future<OctopResponse> testOnnxModel([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/knowledge-bases/onnx-test',
        body: body.isEmpty ? null : body,
      );

  /// GET /api/knowledge-bases/rerank-options — rerank_options
  Future<OctopResponse> rerankOptions([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/knowledge-bases/rerank-options', query));

  /// GET /api/knowledge-bases/{kb_id} — get_base
  Future<OctopResponse> getBase(
    String kbId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/knowledge-bases/$kbId', query));

  /// PATCH /api/knowledge-bases/{kb_id} — update_base
  Future<OctopResponse> updateBase(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/knowledge-bases/$kbId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/knowledge-bases/{kb_id} — delete_base
  Future<OctopResponse> deleteBase(
    String kbId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/knowledge-bases/$kbId', query));

  /// PUT /api/knowledge-bases/{kb_id}/agent-grants — replace per-agent read/write grants
  Future<OctopResponse> replaceAgentGrants(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/knowledge-bases/$kbId/agent-grants',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/knowledge-bases/{kb_id}/avatar — upload_kb_avatar
  Future<OctopResponse> uploadKbAvatar(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/avatar',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/knowledge-bases/{kb_id}/avatar — get_kb_avatar
  Future<OctopResponse> getKbAvatar(
    String kbId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/knowledge-bases/$kbId/avatar', query));

  /// DELETE /api/knowledge-bases/{kb_id}/avatar — delete_kb_avatar
  Future<OctopResponse> deleteKbAvatar(
    String kbId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/knowledge-bases/$kbId/avatar', query));

  /// GET /api/knowledge-bases/{kb_id}/documents — list_documents
  Future<OctopResponse> listDocuments(
    String kbId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/knowledge-bases/$kbId/documents', query));

  /// POST /api/knowledge-bases/{kb_id}/documents — upload_document
  Future<OctopResponse> uploadDocument(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/documents',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/knowledge-bases/{kb_id}/documents/text — create_text_document
  Future<OctopResponse> createTextDocument(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/documents/text',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/knowledge-bases/{kb_id}/documents/{doc_id} — delete_document
  Future<OctopResponse> deleteDocument(
    String kbId,
    String docId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/knowledge-bases/$kbId/documents/$docId', query),
  );

  /// GET /api/knowledge-bases/{kb_id}/documents/{doc_id}/chunks — list_document_chunks
  Future<OctopResponse> listDocumentChunks(
    String kbId,
    String docId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/knowledge-bases/$kbId/documents/$docId/chunks', query),
  );

  /// GET /api/knowledge-bases/{kb_id}/documents/{doc_id}/content — get_text_document
  Future<OctopResponse> getTextDocument(
    String kbId,
    String docId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/knowledge-bases/$kbId/documents/$docId/content', query),
  );

  /// PUT /api/knowledge-bases/{kb_id}/documents/{doc_id}/content — update_text_document
  Future<OctopResponse> updateTextDocument(
    String kbId,
    String docId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/knowledge-bases/$kbId/documents/$docId/content',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/knowledge-bases/{kb_id}/documents/{doc_id}/file — download_document_file
  Future<OctopResponse> downloadDocumentFile(
    String kbId,
    String docId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/knowledge-bases/$kbId/documents/$docId/file', query),
  );

  /// POST /api/knowledge-bases/{kb_id}/documents/{doc_id}/move — move_document
  Future<OctopResponse> moveDocument(
    String kbId,
    String docId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/documents/$docId/move',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/knowledge-bases/{kb_id}/documents/{doc_id}/preview — preview_document
  Future<OctopResponse> previewDocument(
    String kbId,
    String docId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/knowledge-bases/$kbId/documents/$docId/preview', query),
  );

  /// POST /api/knowledge-bases/{kb_id}/documents/{doc_id}/reindex — reindex_document
  Future<OctopResponse> reindexDocument(
    String kbId,
    String docId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/documents/$docId/reindex',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/knowledge-bases/{kb_id}/documents/{doc_id}/rename — rename_document
  Future<OctopResponse> renameDocument(
    String kbId,
    String docId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/documents/$docId/rename',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/knowledge-bases/{kb_id}/folders — create_folder
  Future<OctopResponse> createFolder(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/folders',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/knowledge-bases/{kb_id}/graph — get_graph
  Future<OctopResponse> getGraph(
    String kbId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/knowledge-bases/$kbId/graph', query));

  /// DELETE /api/knowledge-bases/{kb_id}/graph — delete_graph
  Future<OctopResponse> deleteGraph(
    String kbId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/knowledge-bases/$kbId/graph', query));

  /// POST /api/knowledge-bases/{kb_id}/graph/build — call
  Future<OctopResponse> knowledgeBasesKbIdGraphBuild(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/graph/build',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/knowledge-bases/{kb_id}/graph/entity — get_graph_entity
  Future<OctopResponse> getGraphEntity(
    String kbId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/knowledge-bases/$kbId/graph/entity', query));

  /// POST /api/knowledge-bases/{kb_id}/reindex — reindex_base
  Future<OctopResponse> reindexBase(
    String kbId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/knowledge-bases/$kbId/reindex',
    body: body.isEmpty ? null : body,
  );

  // ══════════ mbti.py ══════════
  /// POST /api/mbti/apply — apply_type
  Future<OctopResponse> applyType([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/mbti/apply', body: body.isEmpty ? null : body);

  /// GET /api/mbti/current — get_current_mbti
  Future<OctopResponse> getCurrentMbti([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/mbti/current', query));

  /// GET /api/mbti/preview/{code} — get_persona_preview
  Future<OctopResponse> getPersonaPreview(
    String code, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/mbti/preview/$code', query));

  /// GET /api/mbti/test/questions — get_test_questions
  Future<OctopResponse> getTestQuestions([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/mbti/test/questions', query));

  /// POST /api/mbti/test/submit — submit_test
  Future<OctopResponse> submitTest([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/mbti/test/submit',
        body: body.isEmpty ? null : body,
      );

  /// GET /api/mbti/types — list_types
  Future<OctopResponse> listTypes([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/mbti/types', query));

  /// GET /api/mbti/types/{code} — get_type
  Future<OctopResponse> getType(
    String code, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/mbti/types/$code', query));

  // ══════════ media_generation.py ══════════
  /// GET /api/ — get_media_generation_settings
  Future<OctopResponse> getMediaGenerationSettings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/', query));

  /// PUT /api/ — put_media_generation_settings
  Future<OctopResponse> putMediaGenerationSettings([
    Map<String, Object?> body = const {},
  ]) => c.request('PUT', '/api/', body: body.isEmpty ? null : body);

  /// GET /api/presets — list_media_provider_presets
  Future<OctopResponse> listMediaProviderPresets([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/presets', query));

  /// POST /api/test — test_media_generation_provider
  Future<OctopResponse> testMediaGenerationProvider([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/test', body: body.isEmpty ? null : body);

  // ══════════ memory.py ══════════
  /// POST /api/agents/{agent_id}/memory/atoms — create_atom
  Future<OctopResponse> createAtom(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/atoms',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/atoms/list — list_atoms
  Future<OctopResponse> listAtoms(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/atoms/list',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/atoms/{atom_id} — get_atom
  Future<OctopResponse> getAtom(
    String agentId,
    String atomId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/atoms/$atomId', query),
  );

  /// POST /api/agents/{agent_id}/memory/atoms/{atom_id}:deprecate — deprecate_atom
  Future<OctopResponse> deprecateAtom(
    String agentId,
    String atomId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/atoms/$atomId:deprecate',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/atoms/{atom_id}:replace — replace_atom
  Future<OctopResponse> replaceAtom(
    String agentId,
    String atomId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/atoms/$atomId:replace',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/candidates/list — list_candidates
  Future<OctopResponse> listCandidates(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/candidates/list',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/candidates/{candidate_id} — get_candidate
  Future<OctopResponse> getCandidate(
    String agentId,
    String candidateId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/candidates/$candidateId', query),
  );

  /// POST /api/agents/{agent_id}/memory/candidates/{candidate_id}:promote — promote_candidate
  Future<OctopResponse> promoteCandidate(
    String agentId,
    String candidateId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/candidates/$candidateId:promote',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/candidates/{candidate_id}:reject — reject_candidate
  Future<OctopResponse> rejectCandidate(
    String agentId,
    String candidateId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/candidates/$candidateId:reject',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/entities/list — list_entities
  Future<OctopResponse> listEntities(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/entities/list',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/entities/{entity_id} — get_entity
  Future<OctopResponse> getEntity(
    String agentId,
    String entityId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/entities/$entityId', query),
  );

  /// POST /api/agents/{agent_id}/memory/episodes/list — list_episodes
  Future<OctopResponse> listEpisodes(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/episodes/list',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/episodes/{episode_id} — get_episode
  Future<OctopResponse> getEpisode(
    String agentId,
    String episodeId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/episodes/$episodeId', query),
  );

  /// GET /api/agents/{agent_id}/memory/extract-config — get_extract_config
  Future<OctopResponse> getExtractConfig(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/extract-config', query),
  );

  /// PUT /api/agents/{agent_id}/memory/extract-config — put_extract_config
  Future<OctopResponse> putExtractConfig(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/memory/extract-config',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/journal/list — list_journal
  Future<OctopResponse> listJournal(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/journal/list',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/journal/recent — recent_journal
  Future<OctopResponse> recentJournal(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/journal/recent', query),
  );

  /// POST /api/agents/{agent_id}/memory/raw_events/list — list_raw_events
  Future<OctopResponse> listRawEvents(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/raw_events/list',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/memory/raw_events/{event_id} — get_raw_event
  Future<OctopResponse> getRawEvent(
    String agentId,
    String eventId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/raw_events/$eventId', query),
  );

  /// GET /api/agents/{agent_id}/memory/stats/atom_kinds — stats_atom_kinds
  Future<OctopResponse> statsAtomKinds(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/stats/atom_kinds', query),
  );

  /// GET /api/agents/{agent_id}/memory/stats/counts — stats_counts
  Future<OctopResponse> statsCounts(
    String agentId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/agents/$agentId/memory/stats/counts', query));

  /// GET /api/agents/{agent_id}/memory/stats/growth — stats_growth
  Future<OctopResponse> statsGrowth(
    String agentId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/agents/$agentId/memory/stats/growth', query));

  /// GET /api/agents/{agent_id}/memory/terminal/about_me
  Future<OctopResponse> terminalAboutMe(String agentId, [int limit = 5]) =>
      c.request(
        'GET',
        _url('/api/agents/$agentId/memory/terminal/about_me', {
          'limit': limit.toString(),
        }),
      );

  /// GET /api/agents/{agent_id}/memory/terminal/current_focus
  Future<OctopResponse> terminalCurrentFocus(String agentId, [int limit = 5]) =>
      c.request(
        'GET',
        _url('/api/agents/$agentId/memory/terminal/current_focus', {
          'limit': limit.toString(),
        }),
      );

  /// GET /api/agents/{agent_id}/memory/terminal/things_you_told_me
  Future<OctopResponse> terminalThingsYouToldMe(
    String agentId, [
    int limit = 5,
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/terminal/things_you_told_me', {
      'limit': limit.toString(),
    }),
  );

  /// GET /api/agents/{agent_id}/memory/terminal/recent_stories
  Future<OctopResponse> terminalRecentStories(
    String agentId, [
    int limit = 5,
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/terminal/recent_stories', {
      'limit': limit.toString(),
    }),
  );

  /// GET /api/agents/{agent_id}/memory/terminal/entities
  Future<OctopResponse> terminalEntities(String agentId, [int limit = 5]) =>
      c.request(
        'GET',
        _url('/api/agents/$agentId/memory/terminal/entities', {
          'limit': limit.toString(),
        }),
      );

  /// GET /api/agents/{agent_id}/memory/portrait — 主人画像（HUMAN.md 或记忆引导）
  Future<OctopResponse> humanPortrait(String agentId) =>
      c.request('GET', '/api/agents/$agentId/memory/portrait');

  /// GET /api/memory/promotions — root 待确认/已处理的记忆提升
  Future<OctopResponse> memoryPromotions([
    String status = 'pending',
    int limit = 20,
  ]) => c.request(
    'GET',
    _url('/api/memory/promotions', {
      'status': status,
      'limit': limit.toString(),
    }),
  );

  /// POST /api/memory/promotions/{id}/approve
  Future<OctopResponse> approveMemoryPromotion(String promotionId) =>
      c.request('POST', '/api/memory/promotions/$promotionId/approve');

  /// POST /api/memory/promotions/{id}/reject
  Future<OctopResponse> rejectMemoryPromotion(String promotionId) =>
      c.request('POST', '/api/memory/promotions/$promotionId/reject');

  // ══════════ memory_portable.py ══════════
  /// POST /api/agents/{agent_id}/memory/portable/adopt — adopt_agent_memory
  Future<OctopResponse> adoptAgentMemory(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/portable/adopt',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/portable/doctor — doctor_agent_memory
  Future<OctopResponse> doctorAgentMemory(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/portable/doctor',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/portable/pack — pack_agent_memory
  Future<OctopResponse> packAgentMemory(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/portable/pack',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/memory/portable/sources — list_portable_sources
  Future<OctopResponse> listPortableSources([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/memory/portable/sources', query));

  // ══════════ memory_storage.py ══════════
  /// GET /api/agents/{agent_id}/memory/storage/backups — backups
  Future<OctopResponse> backups(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/storage/backups', query),
  );

  /// DELETE /api/agents/{agent_id}/memory/storage/backups — delete_backup
  Future<OctopResponse> deleteBackup(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/agents/$agentId/memory/storage/backups', query),
  );

  /// GET /api/agents/{agent_id}/memory/storage/check — check_storage
  Future<OctopResponse> checkStorage(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/storage/check', query),
  );

  /// GET /api/agents/{agent_id}/memory/storage/maintenance — maintenance_status
  Future<OctopResponse> maintenanceStatus(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/memory/storage/maintenance', query),
  );

  /// POST /api/agents/{agent_id}/memory/storage/maintenance — start_maintenance
  Future<OctopResponse> startMaintenance(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/storage/maintenance',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/memory/storage/restore — restore
  Future<OctopResponse> restore(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/memory/storage/restore',
    body: body.isEmpty ? null : body,
  );

  // ══════════ plugins.py ══════════
  /// GET /api/plugins — list_plugins
  Future<OctopResponse> listPlugins([Map<String, String> query = const {}]) =>
      c.request('GET', _url('/api/plugins', query));

  /// GET /api/plugins/agents/{agent_id} — list_agent_plugins
  Future<OctopResponse> listAgentPlugins(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/plugins/agents/$agentId', query));

  /// PATCH /api/plugins/agents/{agent_id} — patch_agent_plugins
  Future<OctopResponse> patchAgentPlugins(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/plugins/agents/$agentId',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/plugins/agents/{agent_id}/tools — list_agent_plugin_tools
  Future<OctopResponse> listAgentPluginTools(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/plugins/agents/$agentId/tools', query));

  /// PATCH /api/plugins/agents/{agent_id}/tools — patch_agent_plugin_tools
  Future<OctopResponse> patchAgentPluginTools(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/plugins/agents/$agentId/tools',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/plugins/install — install_plugin
  Future<OctopResponse> installPlugin([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/plugins/install',
        body: body.isEmpty ? null : body,
      );

  /// GET /api/plugins/market — list_market_plugins
  Future<OctopResponse> listMarketPlugins([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/plugins/market', query));

  /// POST /api/plugins/market/{plugin_id}/install — install_market_plugin
  Future<OctopResponse> installMarketPlugin(
    String pluginId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/plugins/market/$pluginId/install',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/plugins/market/{plugin_id}/ui/{file_path:path} — get_market_plugin_ui_asset
  Future<OctopResponse> getMarketPluginUiAsset(
    String pluginId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/plugins/market/$pluginId/ui/{file_path:path}', query),
  );

  /// POST /api/plugins/reload — reload_plugins
  Future<OctopResponse> reloadPlugins([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/plugins/reload',
        body: body.isEmpty ? null : body,
      );

  /// POST /api/plugins/upload — upload_plugin
  Future<OctopResponse> uploadPlugin([Map<String, Object?> body = const {}]) =>
      c.request(
        'POST',
        '/api/plugins/upload',
        body: body.isEmpty ? null : body,
      );

  /// PATCH /api/plugins/{plugin_id} — patch_plugin
  Future<OctopResponse> patchPlugin(
    String pluginId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/plugins/$pluginId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/plugins/{plugin_id} — uninstall_plugin
  Future<OctopResponse> uninstallPlugin(
    String pluginId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/plugins/$pluginId', query));

  /// GET /api/plugins/{plugin_id}/ui/{file_path:path} — get_plugin_ui_asset
  Future<OctopResponse> getPluginUiAsset(
    String pluginId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/plugins/$pluginId/ui/{file_path:path}', query),
  );

  // ══════════ preferences.py ══════════
  /// GET /api/preferences — get_preferences
  Future<OctopResponse> getPreferences([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/preferences', query));

  /// PATCH /api/preferences — patch_preferences
  Future<OctopResponse> patchPreferences([
    Map<String, Object?> body = const {},
  ]) =>
      c.request('PATCH', '/api/preferences', body: body.isEmpty ? null : body);

  // ══════════ proactive_care.py ══════════
  /// GET /api/agents/{agent_id}/proactive-care — get_proactive_care_config
  Future<OctopResponse> getProactiveCareConfig(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/proactive-care', query));

  /// PUT /api/agents/{agent_id}/proactive-care — put_proactive_care_config
  Future<OctopResponse> putProactiveCareConfig(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/proactive-care',
    body: body.isEmpty ? null : body,
  );

  // ══════════ search.py ══════════
  /// POST /api/search/{provider_id}/test — call
  Future<OctopResponse> searchProviderIdTest(
    String providerId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/search/$providerId/test',
    body: body.isEmpty ? null : body,
  );

  // ══════════ settings.py ══════════
  /// POST /api/downloads/link — create_download_link
  Future<OctopResponse> createDownloadLink([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/downloads/link',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/downloads/link/{token} — open_download_link
  Future<OctopResponse> openDownloadLink(
    String token, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/downloads/link/$token', query));

  /// POST /api/downloads/local — save_local_download
  Future<OctopResponse> saveLocalDownload([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/downloads/local',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/settings/capabilities — get_capabilities
  Future<OctopResponse> getCapabilities([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/settings/capabilities', query));

  /// GET /api/settings/captcha — get_captcha_settings
  Future<OctopResponse> getCaptchaSettings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/settings/captcha', query));

  /// PUT /api/settings/captcha — put_captcha_settings
  Future<OctopResponse> putCaptchaSettings([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/settings/captcha',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/settings/hitl — get_hitl_settings
  Future<OctopResponse> getHitlSettings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/settings/hitl', query));

  /// GET /api/settings/timezone — get_timezone_settings
  Future<OctopResponse> getTimezoneSettings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/settings/timezone', query));

  /// GET /api/settings/upload — get_upload_settings
  Future<OctopResponse> getUploadSettings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/settings/upload', query));

  /// GET /api/settings/webauthn — get_webauthn_settings
  Future<OctopResponse> getWebauthnSettings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/settings/webauthn', query));

  /// PUT /api/settings/webauthn — put_webauthn_settings
  Future<OctopResponse> putWebauthnSettings([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/settings/webauthn',
    body: body.isEmpty ? null : body,
  );

  // ══════════ skill_packages.py ══════════
  /// GET /api/skill-packages — list_skill_packages
  Future<OctopResponse> listSkillPackages([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skill-packages', query));

  /// POST /api/skill-packages — create_skill_package
  Future<OctopResponse> createSkillPackage([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/skill-packages',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/skill-packages/from-skillhub — create_from_skillhub
  Future<OctopResponse> createFromSkillhub([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/skill-packages/from-skillhub',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/skill-packages/hub/rankings — package_hub_rankings
  Future<OctopResponse> packageHubRankings([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skill-packages/hub/rankings', query));

  /// GET /api/skill-packages/hub/search — package_hub_search
  Future<OctopResponse> packageHubSearch([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skill-packages/hub/search', query));

  /// GET /api/skill-packages/{package_id} — get_skill_package
  Future<OctopResponse> getSkillPackage(
    String packageId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skill-packages/$packageId', query));

  /// PATCH /api/skill-packages/{package_id} — update_skill_package
  Future<OctopResponse> updateSkillPackage(
    String packageId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PATCH',
    '/api/skill-packages/$packageId',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/skill-packages/{package_id} — delete_skill_package
  Future<OctopResponse> deleteSkillPackage(
    String packageId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/skill-packages/$packageId', query));

  /// POST /api/skill-packages/{package_id}/avatar — upload_skill_package_avatar
  Future<OctopResponse> uploadSkillPackageAvatar(
    String packageId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/skill-packages/$packageId/avatar',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/skill-packages/{package_id}/avatar — get_skill_package_avatar
  Future<OctopResponse> getSkillPackageAvatar(
    String packageId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skill-packages/$packageId/avatar', query));

  /// DELETE /api/skill-packages/{package_id}/avatar — delete_skill_package_avatar
  Future<OctopResponse> deleteSkillPackageAvatar(
    String packageId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('DELETE', _url('/api/skill-packages/$packageId/avatar', query));

  /// GET /api/skill-packages/{package_id}/export — export_skill_package
  Future<OctopResponse> exportSkillPackage(
    String packageId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skill-packages/$packageId/export', query));

  /// GET /api/skill-packages/{package_id}/skills — list_package_skills
  Future<OctopResponse> listPackageSkills(
    String packageId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skill-packages/$packageId/skills', query));

  /// POST /api/skill-packages/{package_id}/skills — create_package_skill
  Future<OctopResponse> createPackageSkill(
    String packageId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/skill-packages/$packageId/skills',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/skill-packages/{package_id}/skills/hub/install — hub_install_package_skill
  Future<OctopResponse> hubInstallPackageSkill(
    String packageId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/skill-packages/$packageId/skills/hub/install',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/skill-packages/{package_id}/skills/import — import_package_skill
  Future<OctopResponse> importPackageSkill(
    String packageId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/skill-packages/$packageId/skills/import',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/skill-packages/{package_id}/skills/{slug} — get_package_skill
  Future<OctopResponse> getPackageSkill(
    String packageId,
    String slug, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/skill-packages/$packageId/skills/$slug', query),
  );

  /// PUT /api/skill-packages/{package_id}/skills/{slug} — update_package_skill
  Future<OctopResponse> updatePackageSkill(
    String packageId,
    String slug, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/skill-packages/$packageId/skills/$slug',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/skill-packages/{package_id}/skills/{slug} — delete_package_skill
  Future<OctopResponse> deletePackageSkill(
    String packageId,
    String slug, [
    Map<String, String> query = const {},
  ]) => c.request(
    'DELETE',
    _url('/api/skill-packages/$packageId/skills/$slug', query),
  );

  /// GET /api/skill-packages/{package_id}/skills/{slug}/download — download_package_skill_file
  Future<OctopResponse> downloadPackageSkillFile(
    String packageId,
    String slug, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/skill-packages/$packageId/skills/$slug/download', query),
  );

  /// GET /api/skill-packages/{package_id}/skills/{slug}/file — read_package_skill_file
  Future<OctopResponse> readPackageSkillFile(
    String packageId,
    String slug, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/skill-packages/$packageId/skills/$slug/file', query),
  );

  /// GET /api/skill-packages/{package_id}/skills/{slug}/tree — list_package_skill_tree
  Future<OctopResponse> listPackageSkillTree(
    String packageId,
    String slug, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/skill-packages/$packageId/skills/$slug/tree', query),
  );

  // ══════════ skills.py ══════════
  /// GET /api/agents/{agent_id}/skill-packages — list_skill_package_mounts
  Future<OctopResponse> listSkillPackageMounts(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/skill-packages', query));

  /// PUT /api/agents/{agent_id}/skill-packages — replace_skill_package_mounts
  Future<OctopResponse> replaceSkillPackageMounts(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/skill-packages',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/skill-packages/{package_id}/copy — copy_skill_package_to_workspace
  Future<OctopResponse> copySkillPackageToWorkspace(
    String agentId,
    String packageId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skill-packages/$packageId/copy',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/skills — list_skills
  Future<OctopResponse> listSkills(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/skills', query));

  /// POST /api/agents/{agent_id}/skills — create_skill
  Future<OctopResponse> createSkill(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/skills/copy — copy_skill_from_agent
  Future<OctopResponse> copySkillFromAgent(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills/copy',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/skills/export — export_skills_zip
  Future<OctopResponse> exportSkillsZip(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills/export',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/skills/hub/install — hub_install_skill
  Future<OctopResponse> hubInstallSkill(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills/hub/install',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/skills/hub/rankings — hub_rankings
  Future<OctopResponse> hubRankings(
    String agentId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/agents/$agentId/skills/hub/rankings', query));

  /// GET /api/agents/{agent_id}/skills/hub/search — hub_search_skills
  Future<OctopResponse> hubSearchSkills(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/skills/hub/search', query));

  /// POST /api/agents/{agent_id}/skills/import — import_skill_from_url
  Future<OctopResponse> importSkillFromUrl(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills/import',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/skills/{name} — get_skill
  Future<OctopResponse> getSkill(
    String agentId,
    String name, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/skills/$name', query));

  /// PUT /api/agents/{agent_id}/skills/{name} — update_skill
  Future<OctopResponse> updateSkill(
    String agentId,
    String name, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/skills/$name',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/agents/{agent_id}/skills/{name} — delete_skill
  Future<OctopResponse> deleteSkill(
    String agentId,
    String name, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/agents/$agentId/skills/$name', query));

  /// POST /api/agents/{agent_id}/skills/{name}/disable — disable_skill
  Future<OctopResponse> disableSkill(
    String agentId,
    String name, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills/$name/disable',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/skills/{name}/enable — enable_skill
  Future<OctopResponse> enableSkill(
    String agentId,
    String name, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills/$name/enable',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/skills/{name}/export — call
  Future<OctopResponse> agentsAgentIdSkillsNameExport(
    String agentId,
    String name, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/agents/$agentId/skills/$name/export', query));

  /// POST /api/agents/{agent_id}/skills/{name}/push-to-package — push_workspace_skill_to_package
  Future<OctopResponse> pushWorkspaceSkillToPackage(
    String agentId,
    String name, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/skills/$name/push-to-package',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/skills/hub/rankings — hub_rankings_global
  Future<OctopResponse> hubRankingsGlobal([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skills/hub/rankings', query));

  /// GET /api/skills/hub/search — hub_search_skills_global
  Future<OctopResponse> hubSearchSkillsGlobal([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/skills/hub/search', query));

  // ══════════ slash.py ══════════
  /// GET /api/slash/commands — list_slash_commands
  Future<OctopResponse> listSlashCommands([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/slash/commands', query));

  // ══════════ subagents.py ══════════
  /// GET /api/agents/{agent_id}/subagents — list_subagents
  Future<OctopResponse> listSubagents(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/subagents', query));

  /// POST /api/agents/{agent_id}/subagents/install — install_subagent
  Future<OctopResponse> installSubagent(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/subagents/install',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/subagent-catalog — list_subagent_catalog
  Future<OctopResponse> listSubagentCatalog([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/subagent-catalog', query));

  /// GET /api/subagent-catalog/divisions — list_subagent_divisions
  Future<OctopResponse> listSubagentDivisions([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/subagent-catalog/divisions', query));

  /// GET /api/subagent-catalog/{slug} — get_subagent_catalog_item
  Future<OctopResponse> getSubagentCatalogItem(
    String slug, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/subagent-catalog/$slug', query));

  // ══════════ terminal.py ══════════
  /// GET /api/agents/{agent_id}/terminal/context — terminal_context
  Future<OctopResponse> terminalContext(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/terminal/context', query));

  // ══════════ text_assist.py ══════════
  /// POST /api/text/assist — text_assist
  Future<OctopResponse> textAssist([Map<String, Object?> body = const {}]) =>
      c.request('POST', '/api/text/assist', body: body.isEmpty ? null : body);

  // ══════════ uploads.py ══════════
  /// POST /api/agents/{agent_id}/upload — upload_attachment
  Future<OctopResponse> uploadAttachment(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/upload',
    body: body.isEmpty ? null : body,
  );

  // ══════════ voice.py ══════════
  /// GET /api/ — admin_list_voice_providers
  Future<OctopResponse> adminListVoiceProviders([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/', query));

  /// POST /api/ — admin_create_voice_provider
  Future<OctopResponse> adminCreateVoiceProvider([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/', body: body.isEmpty ? null : body);

  /// GET /api/active — get_active_voice
  Future<OctopResponse> getActiveVoice([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/active', query));

  /// PUT /api/active — set_active_voice
  Future<OctopResponse> setActiveVoice([
    Map<String, Object?> body = const {},
  ]) => c.request('PUT', '/api/active', body: body.isEmpty ? null : body);

  /// GET /api/presets — list_voice_presets
  Future<OctopResponse> listVoicePresets([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/presets', query));

  /// GET /api/providers — list_voice_providers
  Future<OctopResponse> listVoiceProviders([
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/providers', query));

  /// POST /api/stt — transcribe_audio
  Future<OctopResponse> transcribeAudio([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/stt', body: body.isEmpty ? null : body);

  /// POST /api/test-configuration — admin_test_voice_configuration
  Future<OctopResponse> adminTestVoiceConfiguration([
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/test-configuration',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/tts — synthesize_speech
  Future<OctopResponse> synthesizeSpeech([
    Map<String, Object?> body = const {},
  ]) => c.request('POST', '/api/tts', body: body.isEmpty ? null : body);

  /// PATCH /api/{provider_id} — admin_patch_voice_provider
  Future<OctopResponse> adminPatchVoiceProvider(
    String providerId, [
    Map<String, Object?> body = const {},
  ]) =>
      c.request('PATCH', '/api/$providerId', body: body.isEmpty ? null : body);

  /// DELETE /api/{provider_id} — admin_delete_voice_provider
  Future<OctopResponse> adminDeleteVoiceProvider(
    String providerId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/$providerId', query));

  /// POST /api/{provider_id}/test — admin_test_voice_provider
  Future<OctopResponse> adminTestVoiceProvider(
    String providerId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/$providerId/test',
    body: body.isEmpty ? null : body,
  );

  // ══════════ workspace.py ══════════
  /// GET /api/agents/{agent_id}/media/preview — preview_media
  Future<OctopResponse> previewMedia(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/media/preview', query));

  /// GET /api/agents/{agent_id}/workspace/archive — export_workspace_archive
  Future<OctopResponse> exportWorkspaceArchive(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/workspace/archive', query));

  /// POST /api/agents/{agent_id}/workspace/archive — import_workspace_archive
  Future<OctopResponse> importWorkspaceArchive(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/workspace/archive',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/workspace/doc — read_doc
  Future<OctopResponse> readDoc(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/workspace/doc', query));

  /// PUT /api/agents/{agent_id}/workspace/doc — write_doc
  Future<OctopResponse> writeDoc(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/workspace/doc',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/workspace/download — download_file
  Future<OctopResponse> downloadFile(
    String agentId, [
    Map<String, String> query = const {},
  ]) =>
      c.request('GET', _url('/api/agents/$agentId/workspace/download', query));

  /// GET /api/agents/{agent_id}/workspace/file — read_file
  Future<OctopResponse> readFile(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/workspace/file', query));

  /// PUT /api/agents/{agent_id}/workspace/file — write_file
  Future<OctopResponse> writeFile(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'PUT',
    '/api/agents/$agentId/workspace/file',
    body: body.isEmpty ? null : body,
  );

  /// DELETE /api/agents/{agent_id}/workspace/file — delete_workspace_file
  Future<OctopResponse> deleteWorkspaceFile(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('DELETE', _url('/api/agents/$agentId/workspace/file', query));

  /// GET /api/agents/{agent_id}/workspace/glob — glob_files
  Future<OctopResponse> globFiles(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/workspace/glob', query));

  /// GET /api/agents/{agent_id}/workspace/grep — grep_files
  Future<OctopResponse> grepFiles(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/workspace/grep', query));

  /// GET /api/agents/{agent_id}/workspace/mention-index — call
  Future<OctopResponse> agentsAgentIdWorkspaceMentionIndex(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request(
    'GET',
    _url('/api/agents/$agentId/workspace/mention-index', query),
  );

  /// POST /api/agents/{agent_id}/workspace/mkdir — mkdir_workspace_dir
  Future<OctopResponse> mkdirWorkspaceDir(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/workspace/mkdir',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/agents/{agent_id}/workspace/move — move_workspace_file
  Future<OctopResponse> moveWorkspaceFile(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/workspace/move',
    body: body.isEmpty ? null : body,
  );

  /// GET /api/agents/{agent_id}/workspace/tree — list_tree
  Future<OctopResponse> listTree(
    String agentId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/agents/$agentId/workspace/tree', query));

  /// POST /api/agents/{agent_id}/workspace/upload — upload_file
  Future<OctopResponse> uploadFile(
    String agentId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/agents/$agentId/workspace/upload',
    body: body.isEmpty ? null : body,
  );

  // ══════════ tickets.py ══════════
  /// GET /api/tickets/{ticket_id} — get_ticket
  Future<OctopResponse> getTicket(
    String ticketId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/tickets/$ticketId', query));

  /// GET /api/tickets/{ticket_id}/events — list_ticket_events
  Future<OctopResponse> ticketEvents(
    String ticketId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/tickets/$ticketId/events', query));

  /// GET /api/tickets/{ticket_id}/assignments — list_ticket_assignments
  Future<OctopResponse> ticketAssignments(
    String ticketId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/tickets/$ticketId/assignments', query));

  /// GET /api/tickets/{ticket_id}/subscriptions — list_ticket_subscriptions
  Future<OctopResponse> ticketSubscriptions(
    String ticketId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/tickets/$ticketId/subscriptions', query));

  /// GET /api/tickets/{ticket_id}/artifacts — list_ticket_artifacts
  Future<OctopResponse> ticketArtifacts(
    String ticketId, [
    Map<String, String> query = const {},
  ]) => c.request('GET', _url('/api/tickets/$ticketId/artifacts', query));

  /// POST /api/tickets/{ticket_id}/answer — answer_ticket
  Future<OctopResponse> ticketAnswer(
    String ticketId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/tickets/$ticketId/answer',
    body: body.isEmpty ? null : body,
  );

  /// POST /api/tickets/{ticket_id}/resume — resume_ticket
  Future<OctopResponse> ticketResume(String ticketId) =>
      c.request('POST', '/api/tickets/$ticketId/resume');

  /// POST /api/tickets/{ticket_id}/stop — stop_ticket
  Future<OctopResponse> ticketStop(String ticketId) =>
      c.request('POST', '/api/tickets/$ticketId/stop');

  /// POST /api/tickets/{ticket_id}/review — review_ticket
  Future<OctopResponse> ticketReview(
    String ticketId, [
    Map<String, Object?> body = const {},
  ]) => c.request(
    'POST',
    '/api/tickets/$ticketId/review',
    body: body.isEmpty ? null : body,
  );
}

/// 与 Kotlin `OctopApi.url` 一致：query 为空时直接返回 path。
String _url(String path, Map<String, String> query) {
  if (query.isEmpty) return path;
  return '$path?${query.entries.map((e) => '${e.key}=${_enc(e.value)}').join('&')}';
}

/// 近似 Java URLEncoder：空格转 `+`（其余交给 Uri.encodeComponent）。
String _enc(String s) => Uri.encodeComponent(s).replaceAll('%20', '+');
