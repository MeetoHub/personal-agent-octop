import 'package:flutter/services.dart';

class PhoneStatus {
  const PhoneStatus({
    required this.state,
    required this.stateDetail,
    required this.accessibility,
    required this.allowRouter,
    required this.allowForeground,
    required this.contacts,
    required this.sms,
    required this.calendar,
    required this.location,
    required this.photos,
    required this.notifications,
  });

  final String state;
  final String stateDetail;
  final bool accessibility;
  final bool allowRouter;
  final bool allowForeground;
  final bool contacts;
  final bool sms;
  final bool calendar;
  final bool location;
  final bool photos;
  final bool notifications;
}

class NativePhone {
  static const _channel = MethodChannel('octop/native');

  static Future<({String status, String detail})> shellStatus() async {
    final v = await _channel.invokeMapMethod<String, Object?>(
          'phone.shellStatus',
        ) ??
        const {};
    return (
      status: '${v['status'] ?? 'unknown'}',
      detail: '${v['detail'] ?? ''}',
    );
  }

  static Future<void> beginPairing() =>
      _channel.invokeMethod<void>('phone.beginPairing');

  static Future<void> retryShell() =>
      _channel.invokeMethod<void>('phone.retryShell');

  static Future<void> unpair() => _channel.invokeMethod<void>('phone.unpair');

  static Future<PhoneStatus> status() async {
    final v = await _channel.invokeMapMethod<String, Object?>('phone.status') ??
        const {};
    return PhoneStatus(
      state: '${v['state'] ?? 'stopped'}',
      stateDetail: '${v['stateDetail'] ?? ''}',
      accessibility: v['accessibility'] == true,
      allowRouter: v['allowRouter'] == true,
      allowForeground: v['allowForeground'] == true,
      contacts: v['contacts'] == true,
      sms: v['sms'] == true,
      calendar: v['calendar'] == true,
      location: v['location'] == true,
      photos: v['photos'] == true,
      notifications: v['notifications'] == true,
    );
  }

  static Future<bool> start() async =>
      await _channel.invokeMethod<bool>('phone.start') ?? false;

  static Future<void> stop() => _channel.invokeMethod<void>('phone.stop');

  static Future<void> setAllowRouter(bool value) => _channel.invokeMethod<void>(
        'phone.setAllowRouter',
        {'value': value},
      );

  static Future<void> setAllowForeground(bool value) =>
      _channel.invokeMethod<void>(
        'phone.setAllowForeground',
        {'value': value},
      );

  static Future<void> requestDataPermissions() =>
      _channel.invokeMethod<void>('phone.requestDataPermissions');

  static Future<void> openAccessibility() =>
      _channel.invokeMethod<void>('phone.openAccessibility');

  static Future<void> openDeveloperSettings() =>
      _channel.invokeMethod<void>('phone.openDeveloperSettings');

  static Future<void> openNotificationAccess() =>
      _channel.invokeMethod<void>('phone.openNotificationAccess');

  static Future<({bool developerOptions, bool wirelessDebugging})>
      devFlags() async {
    final v = await _channel.invokeMapMethod<String, Object?>(
          'phone.devFlags',
        ) ??
        const {};
    return (
      developerOptions: v['developerOptions'] == true,
      wirelessDebugging: v['wirelessDebugging'] == true,
    );
  }

  static Future<void> openWirelessDebugging() =>
      _channel.invokeMethod<void>('phone.openWirelessDebugging');
}
