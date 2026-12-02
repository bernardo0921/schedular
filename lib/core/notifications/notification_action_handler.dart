import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/features/activities/data/activity_repository.dart';
import 'package:schedule/features/tasks/data/task_repository.dart';

/// Handles notification action taps (`MARK_DONE`, `START_TIMER`, `SNOOZE_10M`).
Future<void> handleNotificationActionResponse(
  NotificationResponse response, {
  required TaskRepository taskRepository,
  required ActivityRepository activityRepository,
  required NotificationService notifications,
  DateTime? now,
}) async {
  final payload = NotificationService.decodePayload(response.payload);
  if (payload == null) return;

  final type = payload['type'] as String?;
  final id = (payload['id'] as num?)?.toInt();
  final title = payload['title'] as String? ?? '';
  final categoryId = (payload['categoryId'] as num?)?.toInt();
  if (type == null || id == null) return;

  switch (response.actionId) {
    case NotificationService.actionMarkDone:
      if (type == 'task') {
        await taskRepository.toggleTaskCompletion(id);
      }
    case NotificationService.actionStartTimer:
      if (type == 'activity') {
        await activityRepository.startActivityTimer(
          activityId: id,
          title: title,
          categoryId: categoryId,
        );
      }
    case NotificationService.actionSnooze10m:
      final snoozedAt = (now ?? DateTime.now()).add(
        const Duration(minutes: 10),
      );
      if (type == 'task') {
        await notifications.scheduleTaskReminder(
          taskId: id,
          title: title,
          scheduledAt: snoozedAt,
          categoryId: categoryId,
        );
      } else if (type == 'activity') {
        await notifications.scheduleActivityReminder(
          activityId: id,
          title: title,
          scheduledAt: snoozedAt,
          categoryId: categoryId,
        );
      }
  }
}

/// Top-level background entry point invoked when a user taps a notification action
/// while the app is backgrounded or terminated.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  final notifications = NotificationService();
  await notifications.initialize();
  try {
    await handleNotificationActionResponse(
      response,
      taskRepository: TaskRepository(db, notifications),
      activityRepository: ActivityRepository(db, notifications),
      notifications: notifications,
    );
  } finally {
    await db.close();
  }
}
