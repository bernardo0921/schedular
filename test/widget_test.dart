import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/database_provider.dart';
import 'package:schedule/features/activities/presentation/screens/activity_tracker_screen.dart';
import 'package:schedule/features/insights/presentation/screens/insights_screen.dart';
import 'package:schedule/features/schedule/presentation/screens/daily_timeline_screen.dart';
import 'package:schedule/features/tasks/presentation/screens/task_list_screen.dart';
import 'package:schedule/main.dart';

import 'helpers/test_database.dart';

void main() {
  testWidgets('renders app shell and switches across all 4 tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWith((ref) {
            final db = createTestDatabase();
            ref.onDispose(db.close);
            return db;
          }),
        ],
        child: const ScheduleApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Initial tab: Schedule
    expect(find.byType(DailyTimelineScreen), findsOneWidget);
    expect(find.byType(TaskListScreen), findsNothing);
    expect(find.byType(ActivityTrackerScreen), findsNothing);
    expect(find.byType(InsightsScreen), findsNothing);

    // Switch to Tasks
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskListScreen), findsOneWidget);
    expect(find.byType(DailyTimelineScreen), findsNothing);

    // Switch to Activities
    await tester.tap(find.text('Activities'));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityTrackerScreen), findsOneWidget);
    expect(find.byType(TaskListScreen), findsNothing);

    // Switch to Insights
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.byType(InsightsScreen), findsOneWidget);
    expect(find.byType(ActivityTrackerScreen), findsNothing);

    // Switch back to Schedule
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(find.byType(DailyTimelineScreen), findsOneWidget);
    expect(find.byType(InsightsScreen), findsNothing);

    // Unmount ProviderScope and flush Drift's zero-duration stream close timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
