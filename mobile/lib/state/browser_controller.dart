import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/sync/sync_repository.dart';
import '../core/ws/browser_stream.dart';

/// 浏览器浮窗三态：浮窗（PIP）→ 半屏抽屉 → 全屏。
enum BrowserStage { pip, half, full }

class BrowserState {
  const BrowserState({
    this.visible = false,
    this.stage = BrowserStage.pip,
    this.frame,
    this.tabs = const [],
    this.url = '',
    this.status = '',
    this.error,
  });

  final bool visible;
  final BrowserStage stage;
  final Uint8List? frame;
  final List<BrowserTab> tabs;
  final String url;
  final String status;
  final String? error;

  /// 抽屉是否展开（半屏或全屏）；保留旧字段语义。
  bool get expanded => stage != BrowserStage.pip;

  BrowserState copyWith({
    bool? visible,
    BrowserStage? stage,
    Uint8List? frame,
    List<BrowserTab>? tabs,
    String? url,
    String? status,
    String? error,
    bool clearError = false,
  }) =>
      BrowserState(
        visible: visible ?? this.visible,
        stage: stage ?? this.stage,
        frame: frame ?? this.frame,
        tabs: tabs ?? this.tabs,
        url: url ?? this.url,
        status: status ?? this.status,
        error: clearError ? null : (error ?? this.error),
      );
}

final browserProvider = NotifierProvider<BrowserController, BrowserState>(
  BrowserController.new,
);

class BrowserController extends Notifier<BrowserState> {
  final SyncRepository _repo = SyncRepository();
  BrowserStreamClient? _client;

  @override
  BrowserState build() {
    ref.onDispose(_close);
    return const BrowserState();
  }

  void show() {
    state = state.copyWith(visible: true, stage: BrowserStage.pip);
    _ensureConnected();
  }

  void hide() {
    state = state.copyWith(visible: false, stage: BrowserStage.pip);
  }

  void toggle() {
    if (state.visible) {
      hide();
    } else {
      show();
    }
  }

  /// 展开到半屏（消息流小卡片 / 浮窗点击的默认目标）。
  void expand() {
    state = state.copyWith(visible: true, stage: BrowserStage.half);
    _ensureConnected();
  }

  /// 展开到全屏。
  void expandFull() {
    state = state.copyWith(visible: true, stage: BrowserStage.full);
    _ensureConnected();
  }

  /// 收起到浮窗；浏览器连接和画面都保留。
  void collapse() {
    state = state.copyWith(stage: BrowserStage.pip);
  }

  void _ensureConnected() {
    if (_client != null) return;
    final client = BrowserStreamClient(
      urlProvider: () => _repo.browserStreamWsUrl(),
      onFrame: (bytes) => state = state.copyWith(frame: bytes),
      onTabs: (tabs) => state = state.copyWith(tabs: tabs),
      onUrl: (url) => state = state.copyWith(url: url),
      onStatus: (status) => state = state.copyWith(status: status),
      onError: (error) => state = state.copyWith(
        error: error,
        clearError: error == null,
      ),
      headersProvider: () => _repo.browserStreamWsHeaders(),
    );
    _client = client;
    client.connect();
  }

  void switchTab(String id) {
    _client?.switchTab(id);
    _ensureConnected();
  }

  void newTab() {
    _client?.newTab();
    _ensureConnected();
  }

  void closeTab(String id) => _client?.closeTab(id);

  void retry() {
    _close();
    _ensureConnected();
    state = state.copyWith(visible: true);
  }

  void _close() {
    _client?.close();
    _client = null;
  }
}
