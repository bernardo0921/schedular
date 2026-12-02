import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/database/database_provider.dart';
import 'package:schedule/core/notifications/notification_action_handler.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/core/utils/date_time_utils.dart';
import 'package:schedule/features/activities/data/activity_repository.dart';
import 'package:schedule/features/schedule/presentation/providers/schedule_providers.dart';
import 'package:schedule/features/schedule/presentation/screens/daily_timeline_screen.dart';
import 'package:schedule/features/schedule/presentation/widgets/day_strip_calendar.dart';
import 'package:schedule/features/schedule/presentation/widgets/time_block_slot.dart';
import 'package:schedule/features/tasks/data/task_repository.dart';

import '../../helpers/test_database.dart';

class _FakeNotificationService implements NotificationService {
  final List<
      ({
        int taskId,
        String title,
        DateTime scheduledAt,
        int? categoryId,
      })> scheduledTasks = [];
  final List<int> canceledTasks = [];
  final List<
      ({
        int activityId,
        String title,
        DateTime scheduledAt,
        int? categoryId,
      })> scheduledActivities = [];
  final List<int> canceledActivities = [];

  @override
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {}

  @override
  Future<void> requestPermissions() async {}

  @override
  Future<void> scheduleTaskReminder({
    required int taskId,
    required String title,
    required DateTime scheduledAt,
    int? categoryId,
  }) async {
    scheduledTasks.add((
      taskId: taskId,
      title: title,
      scheduledAt: scheduledAt,
      categoryId: categoryId,
    ));
  }

  @override
  Future<void> cancelTaskReminder(int taskId) async {
    canceledTasks.add(taskId);
  }

  @override
  Future<void> scheduleActivityReminder({
    required int activityId,
    required String title,
    required DateTime scheduledAt,
    int? categoryId,
  }) async {
    scheduledActivities.add((
      activityId: activityId,
      title: title,
      scheduledAt: scheduledAt,
      categoryId: categoryId,
    ));
  }

  @override
  Future<void> cancelActivityReminder(int activityId) async {
    canceledActivities.add(activityId);
  }

  @override
  Future<void> rescheduleAllPendingReminders(List<Task> tasks) async {}

  @override
  Future<void> rescheduleAllPlannedActivities(
    List<Activity> activities,
  ) async {}
}

void main() {
  group('Schedule providers & overlap unit tests', () {
    late AppDatabase db;
    late _FakeNotificationService fakeNotifications;
    late TaskRepository taskRepository;
    late ActivityRepository activityRepository;
    late ProviderContainer container;

    setUp(() {
      db = createTestDatabase();
      fakeNotifications = _FakeNotificationService();
      taskRepository = TaskRepository(db, fakeNotifications);
      activityRepository = ActivityRepository(db, fakeNotifications);
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(fakeNotifications),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('selectedScheduleDateProvider defaults to today normalized to midnight',
        () {
      final selected = container.read(selectedScheduleDateProvider);
      final today = DateTimeUtils.startOfDay(DateTime.now());

      expect(selected, today);
      expect(selected.hour, 0);
      expect(selected.minute, 0);
      expect(selected.second, 0);

      final arbitrary = DateTime(2026, 12, 5, 16, 45);
      container.read(selectedScheduleDateProvider.notifier).selectDate(arbitrary);
      expect(
        container.read(selectedScheduleDateProvider),
        DateTime(2026, 12, 5),
      );

      container.read(selectedScheduleDateProvider.notifier).goToToday();
      expect(container.read(selectedScheduleDateProvider), today);
    });

    test('buildTimelineBlocks sorts chronologically and detects overlaps only when intervals intersect',
        () {
      final day = DateTime(2026, 12, 2);
      final blocks = buildTimelineBlocks([
        Activity(
          id: 3,
          title: 'Adjacent afternoon',
          startTime: DateTime(day.year, day.month, day.day, 11, 0),
          endTime: DateTime(day.year, day.month, day.day, 12, 0),
          isPlanned: false,
        ),
        Activity(
          id: 1,
          title: 'Morning planned',
          startTime: DateTime(day.year, day.month, day.day, 9, 0),
          endTime: DateTime(day.year, day.month, day.day, 10, 30),
          isPlanned: true,
        ),
        Activity(
          id: 2,
          title: 'Overlapping logged',
          startTime: DateTime(day.year, day.month, day.day, 10, 0),
          endTime: DateTime(day.year, day.month, day.day, 11, 0),
          isPlanned: false,
        ),
      ]);

      expect(blocks.map((b) => b.activity.id), [1, 2, 3]);
      expect(blocks[0].hasOverlap, isTrue);
      expect(blocks[1].hasOverlap, isTrue);
      expect(blocks[2].hasOverlap, isFalse);
    });

    test('ActivityRepository schedules, cancels, and logs planned activity reminders',
        () async {
      final futureStart = DateTime.now().add(const Duration(hours: 2));
      final futureEnd = futureStart.add(const Duration(hours: 1));

      final id = await activityRepository.createActivity(
        title: 'Future focus block',
        startTime: futureStart,
        endTime: futureEnd,
        isPlanned: true,
      );

      expect(fakeNotifications.scheduledActivities, hasLength(1));
      expect(fakeNotifications.scheduledActivities.single.activityId, id);
      expect(
        fakeNotifications.scheduledActivities.single.scheduledAt,
        futureStart,
      );

      final created =
          (await activityRepository.watchFuturePlannedActivities().first)
              .single;
      await activityRepository.confirmAndLogActivity(created);

      expect(fakeNotifications.canceledActivities, contains(id));
      expect(
        await activityRepository.watchFuturePlannedActivities().first,
        isEmpty,
      );

      final deletedId = await activityRepository.createActivity(
        title: 'Canceled block',
        startTime: futureStart,
        endTime: futureEnd,
        isPlanned: true,
      );
      await activityRepository.deleteActivity(deletedId);
      expect(fakeNotifications.canceledActivities, contains(deletedId));
    });

    test('notification payload encoding and action handler execute MARK_DONE, START_TIMER, and SNOOZE_10M',
        () async {
      final rawTaskPayload = NotificationService.encodePayload(
        type: 'task',
        id: 42,
        title: 'Pay rent',
        categoryId: 2,
      );
      final decoded = NotificationService.decodePayload(rawTaskPayload);
      expect(decoded, {
        'type': 'task',
        'id': 42,
        'title': 'Pay rent',
        'categoryId': 2,
      });
      expect(NotificationService.decodePayload('not-json'), isNull);

      final taskId = await taskRepository.createTask(
        title: 'Submit invoice',
        categoryId: 1,
        reminderAt: DateTime.now().add(const Duration(hours: 1)),
      );
      final fixedNow = DateTime(2026, 12, 2, 12, 0);

      // Snooze task reminder 10 minutes ahead.
      await handleNotificationActionResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          id: taskId,
          actionId: NotificationService.actionSnooze10m,
          payload: NotificationService.encodePayload(
            type: 'task',
            id: taskId,
            title: 'Submit invoice',
            categoryId: 1,
          ),
        ),
        taskRepository: taskRepository,
        activityRepository: activityRepository,
        notifications: fakeNotifications,
        now: fixedNow,
      );
      expect(
        fakeNotifications.scheduledTasks.last.scheduledAt,
        fixedNow.add(const Duration(minutes: 10)),
      );
      expect(fakeNotifications.scheduledTasks.last.categoryId, 1);

      // Mark task done from notification action.
      await handleNotificationActionResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          id: taskId,
          actionId: NotificationService.actionMarkDone,
          payload: NotificationService.encodePayload(
            type: 'task',
            id: taskId,
            title: 'Submit invoice',
            categoryId: 1,
          ),
        ),
        taskRepository: taskRepository,
        activityRepository: activityRepository,
        notifications: fakeNotifications,
      );
      expect(await taskRepository.watchAllActiveTasks().first, isEmpty);
      expect(fakeNotifications.canceledTasks, contains(taskId));

      // Snooze & start timer on a planned activity.
      final futureStart = DateTime.now().add(const Duration(hours: 2));
      final activityId = await activityRepository.createActivity(
        title: 'Design review',
        categoryId: 1,
        startTime: futureStart,
        endTime: futureStart.add(const Duration(hours: 1)),
        isPlanned: true,
      );

      await handleNotificationActionResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          id: NotificationService.activityNotificationOffset + activityId,
          actionId: NotificationService.actionSnooze10m,
          payload: NotificationService.encodePayload(
            type: 'activity',
            id: activityId,
            title: 'Design review',
            categoryId: 1,
          ),
        ),
        taskRepository: taskRepository,
        activityRepository: activityRepository,
        notifications: fakeNotifications,
        now: fixedNow,
      );
      expect(
        fakeNotifications.scheduledActivities.last.scheduledAt,
        fixedNow.add(const Duration(minutes: 10)),
      );

      await handleNotificationActionResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          id: NotificationService.activityNotificationOffset + activityId,
          actionId: NotificationService.actionStartTimer,
          payload: NotificationService.encodePayload(
            type: 'activity',
            id: activityId,
            title: 'Design review',
            categoryId: 1,
          ),
        ),
        taskRepository: taskRepository,
        activityRepository: activityRepository,
        notifications: fakeNotifications,
      );

      final todayActivities =
          await activityRepository.watchActivitiesForDate(DateTime.now()).first;
      final started =
          todayActivities.singleWhere((activity) => activity.id == activityId);
      expect(started.isPlanned, isFalse);
      expect(started.endTime, isNull);
      expect(fakeNotifications.canceledActivities, contains(activityId));
    });

    test('dailyScheduleProvider surfaces overdue incomplete tasks only on today and updates on date switch',
        () async {
      final now = DateTime.now();
      final today = DateTimeUtils.startOfDay(now);
      final yesterday = DateTime(today.year, today.month, today.day - 1, 14, 0);
      final tomorrow = DateTime(today.year, today.month, today.day + 1, 10, 0);

      final overdueTaskId = await taskRepository.createTask(
        title: 'Overdue report',
        dueAt: yesterday,
      );
      final completedOverdueId = await taskRepository.createTask(
        title: 'Done overdue',
        dueAt: yesterday,
      );
      await taskRepository.toggleTaskCompletion(completedOverdueId);

      final todayTaskId = await taskRepository.createTask(
        title: 'Today standup',
        dueAt: DateTime(today.year, today.month, today.day, 11, 0),
      );
      final tomorrowTaskId = await taskRepository.createTask(
        title: 'Tomorrow planning',
        dueAt: tomorrow,
      );

      await activityRepository.createActivity(
        title: 'Today planned',
        startTime: DateTime(today.year, today.month, today.day, 9, 0),
        endTime: DateTime(today.year, today.month, today.day, 10, 0),
        isPlanned: true,
      );
      await activityRepository.createActivity(
        title: 'Tomorrow overlap A',
        startTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 13, 0),
        endTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 30),
        isPlanned: true,
      );
      await activityRepository.createActivity(
        title: 'Tomorrow overlap B',
        startTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 0),
        endTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 15, 0),
        isPlanned: false,
      );

      final sub = container.listen(dailyScheduleProvider, (_, _) {});
      addTearDown(sub.close);

      final todayState = await container.read(dailyScheduleProvider.future);
      expect(todayState.date, today);
      expect(
        todayState.dueTasks.map((t) => t.id),
        [overdueTaskId, todayTaskId],
      );
      expect(todayState.timelineBlocks, hasLength(1));
      expect(todayState.timelineBlocks.single.hasOverlap, isFalse);

      // Switch selected date to tomorrow: overdue task disappears, tomorrow's task & overlapping blocks appear.
      container
          .read(selectedScheduleDateProvider.notifier)
          .selectDate(tomorrow);
      final tomorrowState = await container.read(dailyScheduleProvider.future);
      expect(tomorrowState.date, DateTimeUtils.startOfDay(tomorrow));
      expect(tomorrowState.dueTasks.map((t) => t.id), [tomorrowTaskId]);
      expect(tomorrowState.timelineBlocks, hasLength(2));
      expect(tomorrowState.timelineBlocks[0].hasOverlap, isTrue);
      expect(tomorrowState.timelineBlocks[1].hasOverlap, isTrue);
    });
  });

  group('DailyTimelineScreen widget tests', () {
    Future<void> disposeTreeAndFlushDrift(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    }

    Widget buildTestApp(
      AppDatabase db, {
      required _FakeNotificationService notifications,
      required DateTime fixedNow,
    }) {
      return ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          notificationServiceProvider.overrideWithValue(notifications),
          currentTimeProvider.overrideWithValue(AsyncData(fixedNow)),
        ],
        child: const MaterialApp(
          home: DailyTimelineScreen(),
        ),
      );
    }

    testWidgets(
        'renders DayStripCalendar, Tasks Due with completion & time-block action, overlapping blocks, and date switching',
        (tester) async {
      final db = createTestDatabase();
      addTearDown(db.close);

      final fakeNotifications = _FakeNotificationService();
      final taskRepo = TaskRepository(db, fakeNotifications);
      final activityRepo = ActivityRepository(db, fakeNotifications);

      final now = DateTime.now();
      final today = DateTimeUtils.startOfDay(now);
      final fixedNow = DateTime(today.year, today.month, today.day, 8, 30);

      // Choose another day within the same Monday-Sunday week as today so its day pill is visible immediately.
      final otherDayInWeek = today.weekday == DateTime.sunday
          ? DateTime(today.year, today.month, today.day - 1)
          : DateTime(today.year, today.month, today.day + 1);
      final yesterday = DateTime(today.year, today.month, today.day - 1, 15, 0);

      await taskRepo.createTask(
        title: 'Catch up overdue',
        dueAt: yesterday,
      );
      await taskRepo.createTask(
        title: 'Finish sprint review',
        dueAt: DateTime(today.year, today.month, today.day, 16, 0),
      );
      await taskRepo.createTask(
        title: 'Other day task',
        dueAt: DateTime(
          otherDayInWeek.year,
          otherDayInWeek.month,
          otherDayInWeek.day,
          10,
          0,
        ),
      );

      await activityRepo.createActivity(
        title: 'Deep Focus Plan',
        startTime: DateTime(today.year, today.month, today.day, 9, 0),
        endTime: DateTime(today.year, today.month, today.day, 10, 30),
        isPlanned: true,
      );
      await activityRepo.createActivity(
        title: 'Ad-hoc Pairing',
        startTime: DateTime(today.year, today.month, today.day, 10, 0),
        endTime: DateTime(today.year, today.month, today.day, 11, 0),
        isPlanned: false,
      );

      await tester.pumpWidget(
        buildTestApp(
          db,
          notifications: fakeNotifications,
          fixedNow: fixedNow,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DayStripCalendar), findsOneWidget);
      expect(find.text('Tasks Due'), findsOneWidget);
      expect(find.text('Catch up overdue'), findsOneWidget);
      expect(find.text('Finish sprint review'), findsOneWidget);
      expect(find.text('Other day task'), findsNothing);

      // Timeline blocks show planned/logged badges and overlap warning.
      expect(find.byType(TimeBlockSlot), findsNWidgets(2));
      expect(find.text('Deep Focus Plan'), findsOneWidget);
      expect(find.text('Ad-hoc Pairing'), findsOneWidget);
      expect(find.text('Planned'), findsOneWidget);
      expect(find.text('Logged'), findsOneWidget);
      expect(find.text('Overlap'), findsNWidgets(2));

      // Collapse and expand Tasks Due section.
      await tester.tap(find.text('Tasks Due'));
      await tester.pumpAndSettle();
      expect(find.text('Catch up overdue'), findsNothing);

      await tester.tap(find.text('Tasks Due'));
      await tester.pumpAndSettle();
      expect(find.text('Catch up overdue'), findsOneWidget);

      // Complete the first due task inline via checkbox.
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('Catch up overdue'), findsNothing);
      expect(find.text('Finish sprint review'), findsOneWidget);

      // Time-Block the remaining task via ActivityFormSheet.
      await tester.tap(find.text('Time-Block').first);
      await tester.pumpAndSettle();
      expect(find.text('Time-Block Activity'), findsOneWidget);
      await tester.ensureVisible(find.text('Save Time Block'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Time Block'));
      await tester.pumpAndSettle();
      expect(find.byType(TimeBlockSlot), findsNWidgets(3));

      // Switch to another day in the visible week strip.
      await tester.tap(
        find.byKey(
          ValueKey(
            'day_pill_${otherDayInWeek.year}_${otherDayInWeek.month}_${otherDayInWeek.day}',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Other day task'), findsOneWidget);
      expect(find.text('Finish sprint review'), findsNothing);
      expect(find.byType(TimeBlockSlot), findsNothing);

      // Jump back via "Today" button.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Finish sprint review'), findsNWidgets(2));
      expect(find.text('Other day task'), findsNothing);

      await disposeTreeAndFlushDrift(tester);
    });

    testWidgets(
        'highlights active planned block as In Progress and converts finished planned block via Confirm & Log',
        (tester) async {
      final db = createTestDatabase();
      addTearDown(db.close);

      final fakeNotifications = _FakeNotificationService();
      final activityRepo = ActivityRepository(db, fakeNotifications);

      final today = DateTimeUtils.startOfDay(DateTime.now());
      final fixedNow = DateTime(today.year, today.month, today.day, 10, 30);

      final pastId = await activityRepo.createActivity(
        title: 'Morning Standup',
        startTime: DateTime(today.year, today.month, today.day, 9, 0),
        endTime: DateTime(today.year, today.month, today.day, 9, 30),
        isPlanned: true,
      );
      await activityRepo.createActivity(
        title: 'Active Coding Block',
        startTime: DateTime(today.year, today.month, today.day, 10, 0),
        endTime: DateTime(today.year, today.month, today.day, 11, 0),
        isPlanned: true,
      );

      await tester.pumpWidget(
        buildTestApp(
          db,
          notifications: fakeNotifications,
          fixedNow: fixedNow,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Confirm & Log'), findsOneWidget);

      await tester.tap(find.text('Confirm & Log'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm & Log'), findsNothing);
      expect(find.text('Logged'), findsOneWidget);
      expect(fakeNotifications.canceledActivities, contains(pastId));

      await disposeTreeAndFlushDrift(tester);
    });
  });
}
