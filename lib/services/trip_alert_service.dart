import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:vibration/vibration.dart';

import '../models/trip_alert.dart';

/// Vibration and system notifications for trip alerts.
class TripAlertService {
  final _notifications = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _channelId = 'trip_alerts';
  static const _channelName = 'Trip alerts';

  Future<void> _init() async {
    if (_ready) return;
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_lugarlang'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  /// Android 13+ / iOS ask once; returns false when notifications are refused.
  Future<bool> requestPermission() async {
    try {
      await _init();
      final android =
          _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.requestNotificationsPermission() ?? false;
      final ios = _notifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) return await ios.requestPermissions(alert: true, sound: true) ?? false;
    } catch (_) {
      // No notification support (tests, desktop): the in-app popup still works.
    }
    return false;
  }

  /// Vibrates and posts a heads-up notification (shown even with the screen off).
  Future<void> fire(TripAlert alert) async {
    await vibrate(alert.vibration);
    try {
      await _init();
      await _notifications.show(
        id: alert.notificationId,
        title: alert.title,
        body: alert.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: 'Get ready / para now / arrived, during a guided trip',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.navigation,
            enableVibration: true,
            vibrationPattern: Int64List.fromList(alert.vibration),
            styleInformation: BigTextStyleInformation(alert.body),
          ),
          iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
      );
    } catch (_) {
      // Notifications unavailable; vibration and the popup still happen.
    }
  }

  Future<void> vibrate(List<int> pattern) async {
    try {
      if (await Vibration.hasVibrator()) {
        await Vibration.vibrate(pattern: pattern);
        return;
      }
    } catch (_) {
      // fall through to haptics
    }
    await HapticFeedback.heavyImpact();
  }
}
