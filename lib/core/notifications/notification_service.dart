import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Provides the singleton [NotificationService] instance.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

/// Wraps local notification scheduling and timezone setup for tasks and planned activities.
class NotificationService {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _taskChannelId = 'task_reminders';
  static const String _taskChannelName = 'Task Reminders';
  static const String _taskChannelDescription =
      'Scheduled reminders for upcoming tasks';

  static const String _activityChannelId = 'activity_reminders';
  static const String _activityChannelName = 'Planned Activities';
  static const String _activityChannelDescription =
      'Alerts when a planned schedule block starts';

  /// Notification ID offset so planned activity IDs never collide with task IDs.
  static const int activityNotificationOffset = 100000;

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  /// Initializes timezone data, local timezone, and platform notification channels.
  Future<void> initialize() async {
    if (_initialized) return;

    _initializeLocalTimezone();

    if (!_isMobileOrDesktopSupported) {
      _initialized = true;
      return;
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings();
    const linuxSettings = LinuxInitializationSettings(
      defaultActionName: 'Open notification',
    );
    const windowsSettings = WindowsInitializationSettings(
      appName: 'Schedule',
      appUserModelId: 'com.example.schedule',
      guid: 'd7a4f8b2-6c3e-4e1a-9b5c-2d3e4f5a6b7c',
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
      linux: linuxSettings,
      windows: windowsSettings,
    );

    await _plugin.initialize(settings: initSettings);

    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _taskChannelId,
          _taskChannelName,
          description: _taskChannelDescription,
          importance: Importance.high,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _activityChannelId,
          _activityChannelName,
          description: _activityChannelDescription,
          importance: Importance.high,
        ),
      );
    }

    _initialized = true;
  }

  /// Requests OS notification and exact-alarm permissions on Android 13/14+.
  Future<void> requestPermissions() async {
    await initialize();

    if (kIsWeb) return;

    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin == null) return;

      await androidPlugin.requestNotificationsPermission();
      final canExact =
          await androidPlugin.canScheduleExactNotifications() ?? false;
      if (!canExact) {
        await androidPlugin.requestExactAlarmsPermission();
      }
    }
  }

  /// Schedules a local reminder notification for a task at [scheduledAt].
  Future<void> scheduleTaskReminder({
    required int taskId,
    required String title,
    required DateTime scheduledAt,
  }) async {
    await initialize();

    if (!scheduledAt.isAfter(DateTime.now())) {
      await cancelTaskReminder(taskId);
      return;
    }

    if (!_isSchedulingSupported) return;

    await _scheduleNotification(
      notificationId: taskId,
      channelId: _taskChannelId,
      channelName: _taskChannelName,
      channelDescription: _taskChannelDescription,
      notificationTitle: 'Task Reminder',
      notificationBody: title,
      scheduledAt: scheduledAt,
    );
  }

  /// Cancels any pending or delivered reminder notification for [taskId].
  Future<void> cancelTaskReminder(int taskId) async {
    if (!_initialized) return;
    if (!_isMobileOrDesktopSupported) return;
    await _plugin.cancel(id: taskId);
  }

  /// Schedules a local reminder notification for a planned activity at [scheduledAt].
  Future<void> scheduleActivityReminder({
    required int activityId,
    required String title,
    required DateTime scheduledAt,
  }) async {
    await initialize();

    if (!scheduledAt.isAfter(DateTime.now())) {
      await cancelActivityReminder(activityId);
      return;
    }

    if (!_isSchedulingSupported) return;

    await _scheduleNotification(
      notificationId: activityNotificationOffset + activityId,
      channelId: _activityChannelId,
      channelName: _activityChannelName,
      channelDescription: _activityChannelDescription,
      notificationTitle: 'Planned Block Starting',
      notificationBody: title,
      scheduledAt: scheduledAt,
    );
  }

  /// Cancels any pending or delivered reminder notification for [activityId].
  Future<void> cancelActivityReminder(int activityId) async {
    if (!_initialized) return;
    if (!_isMobileOrDesktopSupported) return;
    await _plugin.cancel(id: activityNotificationOffset + activityId);
  }

  /// Reschedules reminders for all incomplete tasks with future reminder times.
  Future<void> rescheduleAllPendingReminders(List<Task> tasks) async {
    await initialize();
    final now = DateTime.now();

    for (final task in tasks) {
      final reminderAt = task.reminderAt;
      if (!task.isCompleted && reminderAt != null && reminderAt.isAfter(now)) {
        await scheduleTaskReminder(
          taskId: task.id,
          title: task.title,
          scheduledAt: reminderAt,
        );
      }
    }
  }

  /// Reschedules reminders for all future planned activities.
  Future<void> rescheduleAllPlannedActivities(List<Activity> activities) async {
    await initialize();
    final now = DateTime.now();

    for (final activity in activities) {
      if (activity.isPlanned && activity.startTime.isAfter(now)) {
        await scheduleActivityReminder(
          activityId: activity.id,
          title: activity.title,
          scheduledAt: activity.startTime,
        );
      }
    }
  }

  Future<void> _scheduleNotification({
    required int notificationId,
    required String channelId,
    required String channelName,
    required String channelDescription,
    required String notificationTitle,
    required String notificationBody,
    required DateTime scheduledAt,
  }) async {
    final scheduledDate = tz.TZDateTime.from(scheduledAt, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
      macOS: const DarwinNotificationDetails(),
    );

    final scheduleMode = await _resolveAndroidScheduleMode();
    try {
      await _plugin.zonedSchedule(
        id: notificationId,
        title: notificationTitle,
        body: notificationBody,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
      );
    } on PlatformException catch (error) {
      if (error.code == 'exact_alarms_not_permitted' &&
          scheduleMode != AndroidScheduleMode.inexactAllowWhileIdle) {
        await _plugin.zonedSchedule(
          id: notificationId,
          title: notificationTitle,
          body: notificationBody,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } else {
        rethrow;
      }
    }
  }

  Future<AndroidScheduleMode> _resolveAndroidScheduleMode() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact =
        await androidPlugin?.canScheduleExactNotifications() ?? false;
    return canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  void _initializeLocalTimezone() {
    tz_data.initializeTimeZones();
    final now = DateTime.now();
    final targetOffset = now.timeZoneOffset;

    tz.Location? matched;
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.currentTimeZone.offset == targetOffset) {
        matched ??= location;
        if (location.currentTimeZone.abbreviation == now.timeZoneName) {
          matched = location;
          break;
        }
      }
    }

    tz.setLocalLocation(matched ?? tz.UTC);
  }

  bool get _isMobileOrDesktopSupported {
    if (kIsWeb) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS ||
      TargetPlatform.linux ||
      TargetPlatform.windows =>
        true,
      _ => false,
    };
  }

  bool get _isSchedulingSupported {
    if (kIsWeb) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS ||
      TargetPlatform.windows =>
        true,
      _ => false,
    };
  }
}
