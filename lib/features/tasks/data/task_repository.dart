import 'package:drift/drift.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/core/utils/date_time_utils.dart';

/// Repository coordinating Drift persistence and reminder scheduling for tasks.
class TaskRepository {
  TaskRepository(this._db, this._notifications);

  final AppDatabase _db;
  final NotificationService _notifications;

  /// Watches all categories ordered by id.
  Stream<List<Category>> watchCategories() {
    return (_db.select(_db.categories)
          ..orderBy([(c) => OrderingTerm.asc(c.id)]))
        .watch();
  }

  /// Watches all incomplete tasks ordered by due date (nulls last), priority, and creation.
  Stream<List<Task>> watchAllActiveTasks() {
    return (_db.select(_db.tasks)
          ..where((t) => t.isCompleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.dueAt,
                  mode: OrderingMode.asc,
                  nulls: NullsOrder.last,
                ),
            (t) => OrderingTerm.desc(t.priority),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  /// Watches all completed tasks ordered by completion timestamp descending.
  Stream<List<Task>> watchCompletedTasks() {
    return (_db.select(_db.tasks)
          ..where((t) => t.isCompleted.equals(true))
          ..orderBy([
            (t) => OrderingTerm(
                  expression: t.completedAt,
                  mode: OrderingMode.desc,
                  nulls: NullsOrder.last,
                ),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  /// Watches active tasks due on the calendar date of [date].
  Stream<List<Task>> watchTasksForDate(DateTime date) {
    final start = DateTimeUtils.startOfDay(date);
    final end = DateTimeUtils.endOfDay(date);

    return (_db.select(_db.tasks)
          ..where(
            (t) =>
                t.isCompleted.equals(false) &
                t.dueAt.isBetweenValues(start, end),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueAt),
            (t) => OrderingTerm.desc(t.priority),
          ]))
        .watch();
  }

  /// Watches active tasks due after the end of [fromDate] (defaults to today).
  Stream<List<Task>> watchUpcomingTasks([DateTime? fromDate]) {
    final endOfReference = DateTimeUtils.endOfDay(fromDate ?? DateTime.now());

    return (_db.select(_db.tasks)
          ..where(
            (t) =>
                t.isCompleted.equals(false) &
                t.dueAt.isBiggerThanValue(endOfReference),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueAt),
            (t) => OrderingTerm.desc(t.priority),
          ]))
        .watch();
  }

  /// Watches incomplete tasks whose due timestamp is before the start of [reference] (defaults to today).
  Stream<List<Task>> watchOverdueTasks([DateTime? reference]) {
    final startOfReference = DateTimeUtils.startOfDay(
      reference ?? DateTime.now(),
    );

    return (_db.select(_db.tasks)
          ..where(
            (t) =>
                t.isCompleted.equals(false) &
                t.dueAt.isSmallerThanValue(startOfReference),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueAt),
            (t) => OrderingTerm.desc(t.priority),
          ]))
        .watch();
  }

  /// Watches incomplete tasks with a due date falling within [start]..[end] inclusive.
  Stream<List<Task>> watchTasksInRange(DateTime start, DateTime end) {
    final rangeStart = DateTimeUtils.startOfDay(start);
    final rangeEnd = DateTimeUtils.endOfDay(end);

    return (_db.select(_db.tasks)
          ..where(
            (t) =>
                t.isCompleted.equals(false) &
                t.dueAt.isBetweenValues(rangeStart, rangeEnd),
          )
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueAt),
          ]))
        .watch();
  }

  /// Creates a new task and schedules a reminder if [reminderAt] is provided.
  Future<int> createTask({
    required String title,
    String? notes,
    int? categoryId,
    int priority = 1,
    DateTime? dueAt,
    DateTime? reminderAt,
    String? rrule,
  }) async {
    final id = await _db.into(_db.tasks).insert(
          TasksCompanion.insert(
            title: title.trim(),
            notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
            categoryId: Value(categoryId),
            priority: Value(priority),
            dueAt: Value(dueAt),
            reminderAt: Value(reminderAt),
            rrule: Value(rrule),
          ),
        );

    if (reminderAt != null) {
      await _notifications.scheduleTaskReminder(
        taskId: id,
        title: title.trim(),
        scheduledAt: reminderAt,
        categoryId: categoryId,
      );
    }

    return id;
  }

  /// Updates an existing [task] and syncs its scheduled reminder.
  Future<void> updateTask(Task task) async {
    await _db.update(_db.tasks).replace(task);

    if (!task.isCompleted && task.reminderAt != null) {
      await _notifications.scheduleTaskReminder(
        taskId: task.id,
        title: task.title,
        scheduledAt: task.reminderAt!,
        categoryId: task.categoryId,
      );
    } else {
      await _notifications.cancelTaskReminder(task.id);
    }
  }

  /// Toggles completion status for [taskId], updating `completedAt` and reminders.
  Future<void> toggleTaskCompletion(int taskId) async {
    final task = await (_db.select(_db.tasks)
          ..where((t) => t.id.equals(taskId)))
        .getSingleOrNull();
    if (task == null) return;

    final nowCompleted = !task.isCompleted;
    await (_db.update(_db.tasks)..where((t) => t.id.equals(taskId))).write(
      TasksCompanion(
        isCompleted: Value(nowCompleted),
        completedAt: Value(nowCompleted ? DateTime.now() : null),
      ),
    );

    if (nowCompleted) {
      await _notifications.cancelTaskReminder(taskId);
    } else if (task.reminderAt != null) {
      await _notifications.scheduleTaskReminder(
        taskId: taskId,
        title: task.title,
        scheduledAt: task.reminderAt!,
        categoryId: task.categoryId,
      );
    }
  }

  /// Deletes [taskId] and cancels its reminder.
  Future<void> deleteTask(int taskId) async {
    await (_db.delete(_db.tasks)..where((t) => t.id.equals(taskId))).go();
    await _notifications.cancelTaskReminder(taskId);
  }

  /// Re-inserts a previously deleted [task] (e.g. for undo) and restores any reminder.
  Future<void> restoreTask(Task task) async {
    await _db.into(_db.tasks).insert(
          TasksCompanion.insert(
            id: Value(task.id),
            title: task.title,
            notes: Value(task.notes),
            categoryId: Value(task.categoryId),
            priority: Value(task.priority),
            dueAt: Value(task.dueAt),
            reminderAt: Value(task.reminderAt),
            rrule: Value(task.rrule),
            isCompleted: Value(task.isCompleted),
            completedAt: Value(task.completedAt),
            createdAt: Value(task.createdAt),
          ),
          mode: InsertMode.insertOrReplace,
        );

    if (!task.isCompleted && task.reminderAt != null) {
      await _notifications.scheduleTaskReminder(
        taskId: task.id,
        title: task.title,
        scheduledAt: task.reminderAt!,
        categoryId: task.categoryId,
      );
    }
  }
}
