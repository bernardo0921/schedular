import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Provides the singleton [NotificationService] instance.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

/// Wraps local notification scheduling and timezone setup for task reminders.
class NotificationService {
  NotificationService([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'task_reminders';
  static const String _channelName = 'Task Reminders';
  static const String _channelDescription =
      'Scheduled reminders for upcoming tasks';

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
      const channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
    }

    _initialized = true;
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

    final scheduledDate = tz.TZDateTime.from(scheduledAt, tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
      macOS: DarwinNotificationDetails(),
    );

    await _plugin.zonedSchedule(
      id: taskId,
      title: 'Task Reminder',
      body: title,
      scheduledDate: scheduledDate,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  /// Cancels any pending or delivered reminder notification for [taskId].
  Future<void> cancelTaskReminder(int taskId) async {
    if (!_initialized) return;
    if (!_isMobileOrDesktopSupported) return;
    await _plugin.cancel(id: taskId);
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

  void _initializeLocalTimezone() {
    tz_data.initializeTimeZones();
    final now = DateTime.now();
    final targetOffsetMs = now.timeZoneOffset.inMilliseconds;

    tz.Location? matched;
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.currentTimeZone.offset == targetOffsetMs) {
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
