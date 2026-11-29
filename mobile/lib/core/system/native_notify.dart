import 'package:flutter/services.dart';

import '../model/models.dart';

const _channel = MethodChannel('octop/native');

class NativeAgenda {
  static Future<void> sync(List<AgendaItem> items) => _channel.invokeMethod<void>(
        'agenda.reschedule',
        {
          'items': [
            for (final item in items)
              {
                'id': item.id,
                'title': item.title,
                'note': item.note,
                'dueAt': item.dueAt,
                'remindAt': item.remindAt,
                'done': item.done,
                'assignedBy': item.assignedBy,
                'createdAt': item.createdAt,
              },
          ],
        },
      );
}

class NativeNotify {
  static Future<void> done(String title, String text) =>
      _channel.invokeMethod<void>('notify.done', {
        'title': title,
        'text': text,
      });

  static Future<void> push({
    required String threadId,
    required String title,
    required String text,
  }) =>
      _channel.invokeMethod<void>('notify.push', {
        'threadId': threadId,
        'title': title,
        'text': text,
      });

  static Future<void> ticket({
    required String ticketId,
    required String title,
    required String text,
  }) =>
      _channel.invokeMethod<void>('notify.ticket', {
        'ticketId': ticketId,
        'title': title,
        'text': text,
      });
}
