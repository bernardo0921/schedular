import 'dart:convert';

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

/// Wraps alarm-grade local notification scheduling, permissions, and payloads.
class NotificationService {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String alarmChannelId = 'schedular_alarm_channel_v2';
  static const String alarmChannelName = 'Scheduled Alarms';
  static const String alarmChannelDescription =
      'High-priority alarm alerts for scheduled tasks and planned activities';

  static const String actionMarkDone = 'MARK_DONE';
  static const String actionStartTimer = 'START_TIMER';
  static const String actionSnooze10m = 'SNOOZE_10M';

  /// Notification ID offset so planned activity IDs never collide with task IDs.
  static const int activityNotificationOffset = 100000;

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  /// Encodes structured metadata for notification action handling.
  static String encodePayload({
    required String type,
    required int id,
    required String title,
    int? categoryId,
  }) {
    return jsonEncode({
      'type': type,
      'id': id,
      'title': title,
      'categoryId': categoryId,
    });
  }

  /// Decodes a notification JSON payload, returning `null` if invalid.
  static Map<String, dynamic>? decodePayload(String? rawPayload) {
    if (rawPayload == null || rawPayload.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(rawPayload);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Initializes timezone data, local timezone, action callbacks, and alarm channel.
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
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

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          onDidReceiveBackgroundNotificationResponse,
    );

    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          alarmChannelId,
          alarmChannelName,
          description: alarmChannelDescription,
          importance: Importance.max,
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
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

  /// Schedules an alarm-grade reminder notification for a task at [scheduledAt].
  Future<void> scheduleTaskReminder({
    required int taskId,
    required String title,
    required DateTime scheduledAt,
    int? categoryId,
  }) async {
    await initialize();

    if (!scheduledAt.isAfter(DateTime.now())) {
      await cancelTaskReminder(taskId);
      return;
    }

    if (!_isSchedulingSupported) return;

    await _scheduleNotification(
      notificationId: taskId,
      notificationTitle: 'Task Reminder',
      notificationBody: title,
      scheduledAt: scheduledAt,
      payload: encodePayload(
        type: 'task',
        id: taskId,
        title: title,
        categoryId: categoryId,
      ),
      actions: const [
        AndroidNotificationAction(
          actionMarkDone,
          'Mark Done',
        ),
        AndroidNotificationAction(
          actionSnooze10m,
          'Snooze 10m',
        ),
      ],
    );
  }

  /// Cancels any pending or delivered reminder notification for [taskId].
  Future<void> cancelTaskReminder(int taskId) async {
    if (!_initialized) return;
    if (!_isMobileOrDesktopSupported) return;
    await _plugin.cancel(id: taskId);
  }

  /// Schedules an alarm-grade reminder for a planned activity at [scheduledAt].
  Future<void> scheduleActivityReminder({
    required int activityId,
    required String title,
    required DateTime scheduledAt,
    int? categoryId,
  }) async {
    await initialize();

    if (!scheduledAt.isAfter(DateTime.now())) {
      await cancelActivityReminder(activityId);
      return;
    }

    if (!_isSchedulingSupported) return;

    await _scheduleNotification(
      notificationId: activityNotificationOffset + activityId,
      notificationTitle: 'Planned Block Starting',
      notificationBody: title,
      scheduledAt: scheduledAt,
      payload: encodePayload(
        type: 'activity',
        id: activityId,
        title: title,
        categoryId: categoryId,
      ),
      actions: const [
        AndroidNotificationAction(
          actionStartTimer,
          'Start Timer',
        ),
        AndroidNotificationAction(
          actionSnooze10m,
          'Snooze 10m',
        ),
      ],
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
          categoryId: task.categoryId,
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
          categoryId: activity.categoryId,
        );
      }
    }
  }

  Future<void> _scheduleNotification({
    required int notificationId,
    required String notificationTitle,
    required String notificationBody,
    required DateTime scheduledAt,
    required String payload,
    required List<AndroidNotificationAction> actions,
  }) async {
    final scheduledDate = tz.TZDateTime.from(scheduledAt, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        alarmChannelId,
        alarmChannelName,
        channelDescription: alarmChannelDescription,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        fullScreenIntent: true,
        enableVibration: true,
        actions: actions,
      ),
      iOS: const DarwinNotificationDetails(),
      macOS: const DarwinNotificationDetails(),
    );

    try {
      await _plugin.zonedSchedule(
        id: notificationId,
        title: notificationTitle,
        body: notificationBody,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
      );
    } on PlatformException catch (error) {
      if (error.code == 'exact_alarms_not_permitted') {
        await _plugin.zonedSchedule(
          id: notificationId,
          title: notificationTitle,
          body: notificationBody,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          payload: payload,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } else {
        rethrow;
      }
    }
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
