// HubApi 的 Dart 迁移：与 HubApi.kt 1:1。
//
// 「我的 → 功能中心」二级页用的只读接口（usage / admin / cloud 等）。
// 这些方法不在已生成的 OctopApi 里（OctopApi 按服务端 routers 逐文件生成，
// 手工补充会被下次重新生成覆盖）。
//
// 路径与 Kotlin 完全一致；usage summary 的 query 在 Kotlin 里是直接插值，
// 这里同样直接插值，不做额外转义。

import 'octop_client.dart';

class HubApi {
  HubApi(this.c);

  final OctopClient c;

  // ── 用量 ──────────────────────────────────────────────

  /// window: today|yesterday|last_7d|last_30d|all；
  /// granularity: total|by_day|by_agent|by_model|by_user
  Future<OctopResponse> usageSummary([
    String window = 'last_30d',
    String granularity = 'by_day',
  ]) => c.request(
    'GET',
    '/api/usage/summary?window=$window&granularity=$granularity',
  );

  Future<OctopResponse> adminUsageSummary([
    String window = 'last_30d',
    String granularity = 'by_day',
  ]) => c.request(
    'GET',
    '/api/admin/usage/summary?window=$window&granularity=$granularity',
  );

  // ── 模型 ──────────────────────────────────────────────

  /// admin 视角：每个模型带 context_window / visibility，普通视角缺这些字段
  Future<OctopResponse> adminProviders() =>
      c.request('GET', '/api/admin/providers');

  Future<OctopResponse> activeModel() =>
      c.request('GET', '/api/providers/active-model');

  Future<OctopResponse> resolvedModels() =>
      c.request('GET', '/api/providers/resolved');

  /// 只改全局默认模型。服务端要 providers 权限，失败会原样回错误。
  Future<OctopResponse> setActiveModel(String providerName, String model) =>
      c.request(
        'PUT',
        '/api/providers/active-model',
        body: {'provider_name': providerName, 'model': model},
      );

  // ── 插件 ──────────────────────────────────────────────

  Future<OctopResponse> plugins() => c.request('GET', '/api/plugins');

  Future<OctopResponse> pluginMarket() =>
      c.request('GET', '/api/plugins/market');

  /// 全局启用/停用。停用会把插件的工具/技能从所有 agent 摘掉，但可逆。
  Future<OctopResponse> setPluginEnabled(String pluginId, bool enabled) =>
      c.request('PATCH', '/api/plugins/$pluginId', body: {'enabled': enabled});

  // ── 安全 ──────────────────────────────────────────────

  Future<OctopResponse> securityPolicy() =>
      c.request('GET', '/api/admin/security');

  Future<OctopResponse> toolGuardRules() =>
      c.request('GET', '/api/admin/security/tool-guard/rules');

  // ── 应用设置 ──────────────────────────────────────────

  Future<OctopResponse> appConfig() =>
      c.request('GET', '/api/admin/app-config');

  // ── 用户 ──────────────────────────────────────────────

  Future<OctopResponse> users() => c.request('GET', '/api/users');

  // ── 存储 ──────────────────────────────────────────────

  Future<OctopResponse> adminStorageBackends() =>
      c.request('GET', '/api/admin/storage-backends');

  // ── 云端协同 ──────────────────────────────────────────

  Future<OctopResponse> cloudStatus() => c.request('GET', '/api/cloud/status');

  Future<OctopResponse> cloudInstances() =>
      c.request('GET', '/api/cloud/instances');
}
