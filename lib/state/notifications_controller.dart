import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/sync/sync_repository.dart';
import '../core/ws/chat_socket.dart' show SocketState;
import '../core/ws/notify_socket.dart';
import 'session_controller.dart';
import 'workspace_controller.dart';

final notificationsProvider =
    NotifierProvider<NotificationController, SocketState>(
  NotificationController.new,
);

class NotificationController extends Notifier<SocketState> {
  static const _channel = MethodChannel('octop/native');
  final SyncRepository _repo = SyncRepository();
  NotifySocket? _socket;

  @override
  SocketState build() {
    ref.listen<SessionStatus>(
      sessionProvider.select((s) => s.status),
      (previous, next) {
        if (next == SessionStatus.loggedIn) {
          connect();
        } else {
          _socket?.close();
          _socket = null;
          state = SocketState.idle;
        }
      },
    );
    if (ref.read(sessionProvider).status == SessionStatus.loggedIn) {
      Future.microtask(connect);
    }
    ref.onDispose(() => _socket?.close());
    return SocketState.idle;
  }

  void connect() {
    if (_socket != null) return;
    final socket = NotifySocket(
      urlProvider: () => _repo.notifyWsUrl(),
      onPush: _onPush,
      onState: (s) => state = s,
      headersProvider: () => _repo.notifyWsHeaders(),
    );
    _socket = socket;
    socket.connect();
  }

  Future<void> _onPush(PushEvent event) async {
    final ticketId = event.ticketId;
    if (ticketId != null && ticketId.isNotEmpty) {
      await _channel.invokeMethod<void>('notify.ticket', {
        'ticketId': ticketId,
        'title': event.agentName,
        'text': event.text,
      });
    } else {
      await _channel.invokeMethod<void>('notify.push', {
        'threadId': event.threadId ?? '',
        'title': event.agentName,
        'text': event.text,
      });
    }
    await ref.read(workspaceProvider.notifier).refresh();
  }
}
