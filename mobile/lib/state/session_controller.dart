import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api/endpoints.dart';
import '../core/api/octop_client.dart';
import '../core/auth/enrollment.dart';
import '../core/auth/native_auth.dart';
import 'package:flutter/services.dart';
import '../core/health/health_sync.dart';
import '../core/sync/sync_repository.dart';

enum SessionStatus { checking, loggedOut, loggedIn }

class SessionState {
  const SessionState({
    required this.status,
    this.endpoint = '',
    this.busy = false,
    this.error,
    this.hint,
  });

  final SessionStatus status;
  final String endpoint;
  final bool busy;
  final String? error;
  final String? hint;

  SessionState copyWith({
    SessionStatus? status,
    String? endpoint,
    bool? busy,
    String? error,
    bool clearError = false,
    String? hint,
    bool clearHint = false,
  }) =>
      SessionState(
        status: status ?? this.status,
        endpoint: endpoint ?? this.endpoint,
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
        hint: clearHint ? null : (hint ?? this.hint),
      );
}

final octopClientProvider = Provider<OctopClient>((ref) {
  final client = OctopClient();
  client.onKeyInvalid = () {
    ref.read(sessionProvider.notifier).onKeyInvalid();
  };
  return client;
});

final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

class SessionController extends Notifier<SessionState> {
  late final OctopClient _client = ref.read(octopClientProvider);

  @override
  SessionState build() {
    SyncRepository().onKeyInvalid = onKeyInvalid;
    Future.microtask(restore);
    return const SessionState(status: SessionStatus.checking);
  }

  /// 冷启动：有 app_key 直接进主界面，顺手探活。
  Future<void> restore() async {
    if (state.status != SessionStatus.checking) return;
    try {
      final snapshot = await NativeAuth.snapshot();
      final endpoint = snapshot.endpoint;
      _client.updateEndpoint(endpoint, snapshot.appKey);
      SyncRepository().setEndpointAndToken(endpoint, snapshot.appKey);
      _linkRestart();
      if (!snapshot.hasAppKey) {
        await NativeAuth.clearAppKey();
        state = SessionState(
          status: SessionStatus.loggedOut,
          endpoint: endpoint,
        );
        return;
      }
      String? hint;
      final health = await _client.get('/api/health');
      if (!health.ok) {
        hint = '没连上：${_readMessage(health)}';
      }
      state = SessionState(
        status: SessionStatus.loggedIn,
        endpoint: endpoint,
        hint: hint,
      );
      _startHealthSync();
    } catch (e) {
      state = SessionState(
        status: SessionStatus.loggedOut,
        error: '恢复登录状态失败：$e',
      );
    }
  }

  Future<void> activate(
    String endpoint,
    String codeInput,
    String deviceName,
  ) async {
    if (state.busy) return;
    final epRaw = endpoint.trim();
    if (epRaw.isEmpty) {
      state = state.copyWith(error: '请填写 NAS 地址');
      return;
    }
    final parsed = Enrollment.parsePaste(codeInput);
    if (parsed == null || parsed.code.trim().isEmpty) {
      state = state.copyWith(
        error: '请填写有效的激活码（或粘贴网页端提供的二维码内容）',
      );
      return;
    }
    final base = (parsed.baseUrl?.trim().isNotEmpty ?? false)
        ? parsed.baseUrl!.trim()
        : epRaw;

    state = state.copyWith(
      busy: true,
      error: null,
      clearError: true,
      hint: null,
      clearHint: true,
    );

    try {
      final info = await NativeAuth.deviceInfo();
      final device = DeviceInfo(
        name: deviceName.trim().isEmpty
            ? (info.name.trim().isEmpty ? 'Android' : info.name.trim())
            : deviceName.trim(),
        model: info.model.trim().isEmpty ? 'Android' : info.model.trim(),
        manufacturer:
            info.manufacturer.trim().isEmpty ? 'unknown' : info.manufacturer.trim(),
        os: info.os.trim(),
        sdk: info.sdk,
      );
      final publicKey = await NativeAuth.publicKeyDerBase64();
      final signature = await NativeAuth.sign(parsed.code);

      _client.updateEndpoint(base, '');
      final response = await _client.post(
        Enrollment.enrollPath,
        Enrollment.buildEnrollBody(
          code: parsed.code,
          devicePubkey: publicKey,
          deviceSignature: signature,
          deviceInfo: device,
        ),
      );

      if (!response.ok) {
        state = state.copyWith(
          busy: false,
          error: Enrollment.enrollErrorMessage(response.code, response.body),
        );
        return;
      }
      final result = Enrollment.parseEnrollResponse(response.body);
      if (result == null) {
        state = state.copyWith(
          busy: false,
          error: 'NAS 返回的激活结果不完整，请稍后再试',
        );
        return;
      }

      await NativeAuth.saveAppKey(
        appKey: result.appKey,
        keyId: result.keyId,
        baseUrl: base,
        deviceInfo: device.encode(),
      );
      final normalized = Endpoints.normalize(base);
      _client.updateEndpoint(normalized, result.appKey);
      SyncRepository().setEndpointAndToken(normalized, result.appKey);
      _linkRestart();
      state = SessionState(
        status: SessionStatus.loggedIn,
        endpoint: normalized,
      );
      _startHealthSync();
    } on DeviceKeyUnavailable catch (e) {
      state = state.copyWith(
        busy: false,
        error: '设备密钥生成/签名失败：${e.message}',
      );
    } catch (e) {
      state = state.copyWith(busy: false, error: e.toString());
    }
  }

  Future<void> logout() async {
    final endpoint = state.endpoint;
    await NativeAuth.clearAppKey();
    _client.updateEndpoint(endpoint, '');
    SyncRepository().setEndpointAndToken(endpoint, '');
    _linkStop();
    HealthSync.instance.stop();
    state = SessionState(
      status: SessionStatus.loggedOut,
      endpoint: endpoint,
    );
  }

  void onKeyInvalid() {
    if (state.status != SessionStatus.loggedIn) return;
    final endpoint = state.endpoint;
    NativeAuth.clearAppKey();
    _client.updateEndpoint(endpoint, '');
    SyncRepository().setEndpointAndToken(endpoint, '');
    _linkStop();
    HealthSync.instance.stop();
    state = SessionState(
      status: SessionStatus.loggedOut,
      endpoint: endpoint,
      error: '该设备已被移除，请在网页端重新授权',
    );
  }

  /// 登录成功/恢复会话后：开 6 小时定时同步，并立刻推一次。
  void _startHealthSync() {
    HealthSync.instance.start();
    unawaited(HealthSync.instance.syncNow());
  }

  void _linkRestart() {
    const MethodChannel('octop/native').invokeMethod<void>('link.restart');
  }

  void _linkStop() {
    const MethodChannel('octop/native').invokeMethod<void>('link.stop');
  }

  String _readMessage(OctopResponse response) {
    final body = response.body.trim();
    if (body.isNotEmpty && body.length < 300) return body;
    return response.code >= 0 ? 'HTTP ${response.code}' : '网络错误';
  }
}
