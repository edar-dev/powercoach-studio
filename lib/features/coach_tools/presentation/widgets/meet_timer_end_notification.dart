import '../../../../core/notifications/notification_scheduler_service.dart';
import '../../../../core/routing/app_paths.dart';

/// Stable OS notification id for the coach meet timer end cue.
const kCoachToolsMeetTimerNotificationId = 'coach_tools_meet_timer';

/// Schedules / cancels the local notification fired when meet countdown ends.
///
/// Mobile-only via [NotificationSchedulerService.supportsLocalNotifications];
/// web and unsupported platforms are safe no-ops.
class MeetTimerEndNotification {
  MeetTimerEndNotification._();

  /// Schedules (or replaces) the end notification [remainingSec] from now.
  static Future<void> scheduleEnd({
    required int remainingSec,
    required String title,
    required String body,
    DateTime Function()? clock,
  }) async {
    if (remainingSec <= 0) {
      await cancel();
      return;
    }
    final now = clock?.call() ?? DateTime.now();
    await NotificationSchedulerService.instance.scheduleAt(
      id: kCoachToolsMeetTimerNotificationId,
      title: title,
      body: body,
      scheduledAtUtc: now.toUtc().add(Duration(seconds: remainingSec)),
      payload: AppPaths.toolsMeetTimer,
    );
  }

  /// Cancels any pending meet-timer end notification.
  static Future<void> cancel() {
    return NotificationSchedulerService.instance.cancelByStableId(
      kCoachToolsMeetTimerNotificationId,
    );
  }
}
