import 'package:flutter/foundation.dart';
import '../platform/app_platform.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../features/settings/data/user_preferences_repository.dart';
import '../routing/root_navigator_key.dart';
import 'calendar_reminder_scheduler.dart';
import 'reminder.dart';

/// Local notification plugin wiring: channels, permissions, zoned schedule, cancel.
class NotificationSchedulerService {
  NotificationSchedulerService._();

  static final NotificationSchedulerService instance =
      NotificationSchedulerService._();

  static const _androidChannelId = 'powercoach_reminders';
  static const _androidChannelName = 'Reminders';
  static const _androidChannelDescription =
      'Session and client reminders scheduled in the app';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  bool get supportsLocalNotifications =>
      !kIsWeb && (isAndroid || isIOS || isMacOS);

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    if (!supportsLocalNotifications) {
      _initialized = true;
      return;
    }

    tz_data.initializeTimeZones();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
      macOS: darwinInit,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationResponse,
    );

    if (isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _androidChannelId,
          _androidChannelName,
          description: _androidChannelDescription,
          importance: Importance.defaultImportance,
        ),
      );
    }

    _initialized = true;
  }

  void _onNotificationResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = appRootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      final router = GoRouter.maybeOf(ctx);
      if (router == null) return;
      router.go(payload);
    });
  }

  /// Ask OS for notification permission. Returns `true` if granted / provisional.
  Future<bool> requestOsPermission() async {
    if (!supportsLocalNotifications) return false;
    await ensureInitialized();

    if (isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      if (granted != null) return granted;
      return true;
    }

    if (isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final r = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return r ?? false;
    }

    if (isMacOS) {
      final mac = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      final r = await mac?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return r ?? false;
    }

    return false;
  }

  Future<bool> _notificationsPreferenceEnabled() async {
    return UserPreferencesRepository.instance.getNotificationsEnabled();
  }

  /// Cancels all pending local notifications for this app.
  Future<void> cancelAllScheduled() async {
    if (!supportsLocalNotifications) return;
    await ensureInitialized();
    await _plugin.cancelAll();
  }

  Future<void> cancelReminder(Reminder reminder) async {
    await cancelByStableId(reminder.id);
  }

  /// Cancels a previously scheduled notification by stable string id.
  ///
  /// No-op on web / unsupported platforms.
  Future<void> cancelByStableId(String id) async {
    if (!supportsLocalNotifications) return;
    await ensureInitialized();
    await _plugin.cancel(Reminder.stableNotificationId(id));
  }

  /// Schedules one reminder at its UTC instant (inexact alarm on Android — Play-friendly).
  Future<void> scheduleReminder(Reminder reminder) async {
    await scheduleAt(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      scheduledAtUtc: reminder.scheduledAtUtc,
      payload: reminder.routePayload,
    );
  }

  /// One-shot local notification at [scheduledAtUtc] (mobile only; no-op on web).
  ///
  /// Respects the user notifications preference. Used by coach rest timer and
  /// calendar reminders.
  Future<void> scheduleAt({
    required String id,
    required String title,
    required String body,
    required DateTime scheduledAtUtc,
    String? payload,
  }) async {
    if (!supportsLocalNotifications) return;
    await ensureInitialized();
    if (!await _notificationsPreferenceEnabled()) return;

    final now = DateTime.now().toUtc();
    if (!scheduledAtUtc.toUtc().isAfter(now)) return;

    final when = tz.TZDateTime.from(scheduledAtUtc.toUtc(), tz.UTC);

    const androidDetails = AndroidNotificationDetails(
      _androidChannelId,
      _androidChannelName,
      channelDescription: _androidChannelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
    );

    await _plugin.zonedSchedule(
      Reminder.stableNotificationId(id),
      title,
      body,
      when,
      details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  }

  /// Re-schedules calendar-linked reminders when notifications preference is on.
  Future<void> syncWithNotificationPreference() async {
    if (!supportsLocalNotifications) return;
    await ensureInitialized();

    if (!await _notificationsPreferenceEnabled()) {
      await _plugin.cancelAll();
      return;
    }

    await _plugin.cancelAll();
    // Calendar path must not depend on deleted ReminderStore.
    await CalendarReminderScheduler.instance.rescheduleUpcoming();
  }

  /// If preference says enabled but OS denied permission, turn preference off.
  Future<void> downgradePreferenceIfOsDenied() async {
    if (!supportsLocalNotifications) return;
    await ensureInitialized();
    final want =
        await UserPreferencesRepository.instance.getNotificationsEnabled();
    if (!want) return;

    var allowed = true;
    if (isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      allowed = await android?.areNotificationsEnabled() ?? true;
    }

    if (!allowed) {
      await UserPreferencesRepository.instance.setNotificationsEnabled(false);
      await _plugin.cancelAll();
    }
  }
}
