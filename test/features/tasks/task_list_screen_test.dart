import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/database/database_provider.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/features/tasks/presentation/screens/task_list_screen.dart';

import '../../helpers/test_database.dart';

class _FakeNotificationService implements NotificationService {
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
  }) async {}

  @override
  Future<void> cancelTaskReminder(int taskId) async {}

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
  Widget buildTestApp() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWith((ref) {
          final db = createTestDatabase();
          ref.onDispose(db.close);
          return db;
        }),
        notificationServiceProvider.overrideWithValue(
          _FakeNotificationService(),
        ),
      ],
      child: const MaterialApp(
        home: TaskListScreen(),
      ),
    );
  }

  Future<void> disposeTreeAndFlushDrift(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  group('TaskListScreen', () {
    testWidgets(
        'creates a task via TaskFormSheet and completes it across filters',
        (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(
        find.text('No active tasks yet. Tap + to create one.'),
        findsOneWidget,
      );

      // Open create task modal bottom sheet
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('New Task'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'Buy groceries',
      );
      await tester.tap(find.text('High'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Create Task'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Task'));
      await tester.pumpAndSettle();

      expect(find.text('Buy groceries'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);

      // Toggle completion checkbox
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      expect(find.text('Buy groceries'), findsNothing);

      // Switch to Completed filter chip
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();

      expect(find.text('Buy groceries'), findsOneWidget);

      await disposeTreeAndFlushDrift(tester);
    });

    testWidgets('swipe to delete removes task and Undo restores it',
        (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'Swipe me',
      );
      await tester.ensureVisible(find.text('Create Task'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Task'));
      await tester.pumpAndSettle();

      expect(find.text('Swipe me'), findsOneWidget);

      await tester.drag(find.byType(Dismissible), const Offset(-500, 0));
      await tester.pumpAndSettle();

      expect(find.text('Swipe me'), findsNothing);
      expect(find.text('Deleted "Swipe me"'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(find.text('Swipe me'), findsOneWidget);

      await disposeTreeAndFlushDrift(tester);
    });
  });
}
