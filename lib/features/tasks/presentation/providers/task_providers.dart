import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/database/database_provider.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/features/tasks/data/task_repository.dart';

/// Filter options for the task list screen.
enum TaskFilter {
  all('All'),
  today('Today'),
  upcoming('Upcoming'),
  completed('Completed');

  const TaskFilter(this.label);

  final String label;
}

/// Provides the [TaskRepository] backed by [AppDatabase] and [NotificationService].
final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final notifications = ref.watch(notificationServiceProvider);
  return TaskRepository(db, notifications);
});

/// Holds the active [TaskFilter] tab selection.
class TaskFilterNotifier extends Notifier<TaskFilter> {
  @override
  TaskFilter build() => TaskFilter.all;

  void setFilter(TaskFilter filter) => state = filter;
}

final taskFilterProvider =
    NotifierProvider<TaskFilterNotifier, TaskFilter>(TaskFilterNotifier.new);

/// Watches all categories from SQLite.
final categoriesStreamProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(taskRepositoryProvider).watchCategories();
});

/// Watches tasks matching the currently selected [TaskFilter].
final filteredTasksProvider = StreamProvider<List<Task>>((ref) {
  final filter = ref.watch(taskFilterProvider);
  final repository = ref.watch(taskRepositoryProvider);

  return switch (filter) {
    TaskFilter.all => repository.watchAllActiveTasks(),
    TaskFilter.today => repository.watchTasksForDate(DateTime.now()),
    TaskFilter.upcoming => repository.watchUpcomingTasks(),
    TaskFilter.completed => repository.watchCompletedTasks(),
  };
});
