import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppEventsState {
  const AppEventsState({
    this.text = '',
    this.paths = const [],
    this.ticketId,
  });

  final String text;
  final List<String> paths;
  final String? ticketId;

  bool get hasShare => text.trim().isNotEmpty || paths.isNotEmpty;
}

final appEventsProvider = NotifierProvider<AppEventsController, AppEventsState>(
  AppEventsController.new,
);

class AppEventsController extends Notifier<AppEventsState> {
  static const _channel = MethodChannel('octop/native');
  Timer? _timer;

  @override
  AppEventsState build() {
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => poll());
    ref.onDispose(() => _timer?.cancel());
    Future.microtask(poll);
    return const AppEventsState();
  }

  Future<void> poll() async {
    try {
      final value = await _channel.invokeMapMethod<String, Object?>(
        'app.takePending',
      );
      if (value == null) return;
      final text = '${value['text'] ?? ''}';
      final paths = (value['paths'] is List)
          ? (value['paths'] as List).map((e) => '$e').toList()
          : const <String>[];
      final ticket = '${value['ticketId'] ?? ''}';
      if (text.trim().isEmpty && paths.isEmpty && ticket.isEmpty) return;
      state = AppEventsState(
        text: text.trim().isEmpty ? state.text : text,
        paths: paths.isEmpty ? state.paths : paths,
        ticketId: ticket.isEmpty ? state.ticketId : ticket,
      );
    } catch (_) {
      // 通道不可用时静默；分享/深链不是主流程
    }
  }

  void consumeShare() {
    state = AppEventsState(ticketId: state.ticketId);
  }

  void consumeTicket() {
    state = AppEventsState(
      text: state.text,
      paths: state.paths,
    );
  }
}
