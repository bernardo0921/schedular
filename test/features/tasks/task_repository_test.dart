import 'package:drift/drift.dart' show Value;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/features/tasks/data/task_repository.dart';

import '../../helpers/test_database.dart';

class FakeNotificationService implements NotificationService {
  final List<({int taskId, String title, DateTime scheduledAt})> scheduled = [];
  final List<int> canceled = [];
  bool initialized = false;

  @override
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    initialized = true;
  }

  @override
  Future<void> requestPermissions() async {}

  @override
  Future<void> scheduleTaskReminder({
    required int taskId,
    required String title,
    required DateTime scheduledAt,
    int? categoryId,
  }) async {
    scheduled.add((taskId: taskId, title: title, scheduledAt: scheduledAt));
  }

  @override
  Future<void> cancelTaskReminder(int taskId) async {
    canceled.add(taskId);
  }

  @override
  Future<void> scheduleActivityReminder({
    required int activityId,
    required String title,
    required DateTime scheduledAt,
    int? categoryId,
  }) async {}

  @override
  Future<void> cancelActivityReminder(int activityId) async {}

  @override
  Future<void> rescheduleAllPendingReminders(List<Task> tasks) async {}

  @override
  Future<void> rescheduleAllPlannedActivities(
    List<Activity> activities,
  ) async {}
}

void main() {
  late AppDatabase db;
  late FakeNotificationService notifications;
  late TaskRepository repository;

  setUp(() {
    db = createTestDatabase();
    notifications = FakeNotificationService();
    repository = TaskRepository(db, notifications);
  });

  tearDown(() async {
    await db.close();
  });

  group('TaskRepository', () {
    test('createTask persists task and schedules reminder when provided',
        () async {
      final reminder = DateTime(2026, 12, 3, 9, 0);
      final id = await repository.createTask(
        title: 'Prepare presentation',
        notes: 'Slides 1-10',
        priority: 2,
        dueAt: DateTime(2026, 12, 3, 10, 0),
        reminderAt: reminder,
      );

      final active = await repository.watchAllActiveTasks().first;
      expect(active, hasLength(1));
      expect(active.first.id, id);
      expect(active.first.title, 'Prepare presentation');
      expect(active.first.priority, 2);

      expect(notifications.scheduled, hasLength(1));
      expect(notifications.scheduled.first.taskId, id);
      expect(notifications.scheduled.first.scheduledAt, reminder);
    });

    test('watchTasksForDate, watchUpcomingTasks, and watchCompletedTasks filter correctly',
        () async {
      final now = DateTime.now();
      final todayAtNoon = DateTime(now.year, now.month, now.day, 12, 0);
      final tomorrowAtNoon = todayAtNoon.add(const Duration(days: 1));

      final todayId = await repository.createTask(
        title: 'Today task',
        dueAt: todayAtNoon,
      );
      final upcomingId = await repository.createTask(
        title: 'Upcoming task',
        dueAt: tomorrowAtNoon,
      );

      expect(
        (await repository.watchTasksForDate(now).first).map((t) => t.id),
        [todayId],
      );
      expect(
        (await repository.watchUpcomingTasks(now).first).map((t) => t.id),
        [upcomingId],
      );
      expect(await repository.watchCompletedTasks().first, isEmpty);
    });

    test('updateTask updates task and syncs reminder', () async {
      final id = await repository.createTask(title: 'Initial title');
      final original = (await repository.watchAllActiveTasks().first).single;

      final newReminder = DateTime(2026, 12, 4, 8, 30);
      await repository.updateTask(
        original.copyWith(
          title: 'Updated title',
          reminderAt: Value(newReminder),
        ),
      );

      final updated = (await repository.watchAllActiveTasks().first).single;
      expect(updated.title, 'Updated title');
      expect(updated.reminderAt, newReminder);
      expect(notifications.scheduled.last.taskId, id);
      expect(notifications.scheduled.last.title, 'Updated title');

      await repository.updateTask(
        updated.copyWith(reminderAt: const Value(null)),
      );
      expect(notifications.canceled, contains(id));
    });

    test('toggleTaskCompletion flips status and cancels/reschedules reminder',
        () async {
      final reminder = DateTime(2026, 12, 5, 14, 0);
      final id = await repository.createTask(
        title: 'Complete me',
        reminderAt: reminder,
      );

      await repository.toggleTaskCompletion(id);
      expect(await repository.watchAllActiveTasks().first, isEmpty);
      final completed = await repository.watchCompletedTasks().first;
      expect(completed, hasLength(1));
      expect(completed.first.completedAt, isNotNull);
      expect(notifications.canceled, contains(id));

      await repository.toggleTaskCompletion(id);
      expect(await repository.watchCompletedTasks().first, isEmpty);
      expect(await repository.watchAllActiveTasks().first, hasLength(1));
      expect(notifications.scheduled, hasLength(2));
    });

    test('deleteTask removes task and cancels reminder; restoreTask restores it',
        () async {
      final reminder = DateTime(2026, 12, 6, 11, 0);
      final id = await repository.createTask(
        title: 'Deletable task',
        reminderAt: reminder,
      );
      final task = (await repository.watchAllActiveTasks().first).single;

      await repository.deleteTask(id);
      expect(await repository.watchAllActiveTasks().first, isEmpty);
      expect(notifications.canceled, contains(id));

      await repository.restoreTask(task);
      final restored = await repository.watchAllActiveTasks().first;
      expect(restored, hasLength(1));
      expect(restored.first.id, id);
      expect(notifications.scheduled, hasLength(2));
    });
  });
}
