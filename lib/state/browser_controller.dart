import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/sync/sync_repository.dart';
import '../core/ws/browser_stream.dart';

class BrowserState {
  const BrowserState({
    this.visible = false,
    this.expanded = false,
    this.frame,
    this.tabs = const [],
    this.url = '',
    this.status = '',
    this.error,
  });

  final bool visible;
  final bool expanded;
  final Uint8List? frame;
  final List<BrowserTab> tabs;
  final String url;
  final String status;
  final String? error;

  BrowserState copyWith({
    bool? visible,
    bool? expanded,
    Uint8List? frame,
    List<BrowserTab>? tabs,
    String? url,
    String? status,
    String? error,
    bool clearError = false,
  }) =>
      BrowserState(
        visible: visible ?? this.visible,
        expanded: expanded ?? this.expanded,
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
    state = state.copyWith(visible: true);
    _ensureConnected();
  }

  void hide() {
    state = state.copyWith(visible: false, expanded: false);
  }

  void toggle() {
    if (state.visible) {
      hide();
    } else {
      show();
    }
  }

  void expand() {
    state = state.copyWith(visible: true, expanded: true);
    _ensureConnected();
  }

  void collapse() => state = state.copyWith(expanded: false);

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
