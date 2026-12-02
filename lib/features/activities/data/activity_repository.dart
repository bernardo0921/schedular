import 'package:drift/drift.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/core/utils/date_time_utils.dart';

/// Repository coordinating Drift persistence and reminder scheduling for activities.
class ActivityRepository {
  ActivityRepository(this._db, this._notifications);

  final AppDatabase _db;
  final NotificationService _notifications;

  /// Watches all activities overlapping the calendar day of [date].
  Stream<List<Activity>> watchActivitiesForDate(DateTime date) {
    return watchActivitiesInRange(date, date);
  }

  /// Watches all activities overlapping the inclusive date range [start]..[end].
  Stream<List<Activity>> watchActivitiesInRange(DateTime start, DateTime end) {
    final rangeStart = DateTimeUtils.startOfDay(start);
    final rangeEnd = DateTimeUtils.endOfDay(end);

    return (_db.select(_db.activities)
          ..where(
            (a) =>
                a.startTime.isSmallerOrEqualValue(rangeEnd) &
                (a.endTime.isBiggerThanValue(rangeStart) |
                    (a.endTime.isNull() &
                        a.startTime.isBiggerOrEqualValue(rangeStart)) |
                    (a.startTime.isBiggerOrEqualValue(rangeStart) &
                        a.endTime.equalsExp(a.startTime))),
          )
          ..orderBy([
            (a) => OrderingTerm.asc(a.startTime),
            (a) => OrderingTerm.asc(a.id),
          ]))
        .watch();
  }

  /// Watches future planned activities starting after [from] (defaults to now).
  Stream<List<Activity>> watchFuturePlannedActivities([DateTime? from]) {
    final threshold = from ?? DateTime.now();

    return (_db.select(_db.activities)
          ..where(
            (a) =>
                a.isPlanned.equals(true) &
                a.startTime.isBiggerThanValue(threshold),
          )
          ..orderBy([
            (a) => OrderingTerm.asc(a.startTime),
            (a) => OrderingTerm.asc(a.id),
          ]))
        .watch();
  }

  /// Creates a new planned or logged [Activity] and schedules an alert if planned in the future.
  Future<int> createActivity({
    required String title,
    int? taskId,
    int? categoryId,
    required DateTime startTime,
    DateTime? endTime,
    bool isPlanned = false,
    String? notes,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedNotes = notes?.trim();

    final id = await _db.into(_db.activities).insert(
          ActivitiesCompanion.insert(
            title: trimmedTitle,
            taskId: Value(taskId),
            categoryId: Value(categoryId),
            startTime: startTime,
            endTime: Value(endTime),
            isPlanned: Value(isPlanned),
            notes: Value(
              trimmedNotes == null || trimmedNotes.isEmpty ? null : trimmedNotes,
            ),
          ),
        );

    if (isPlanned && startTime.isAfter(DateTime.now())) {
      await _notifications.scheduleActivityReminder(
        activityId: id,
        title: trimmedTitle,
        scheduledAt: startTime,
        categoryId: categoryId,
      );
    }

    return id;
  }

  /// Updates an existing [activity] and syncs its planned notification.
  Future<void> updateActivity(Activity activity) async {
    await _db.update(_db.activities).replace(activity);

    if (activity.isPlanned && activity.startTime.isAfter(DateTime.now())) {
      await _notifications.scheduleActivityReminder(
        activityId: activity.id,
        title: activity.title,
        scheduledAt: activity.startTime,
        categoryId: activity.categoryId,
      );
    } else {
      await _notifications.cancelActivityReminder(activity.id);
    }
  }

  /// Starts a live running timer (`endTime = null, isPlanned = false`),
  /// stopping any currently active timer first.
  ///
  /// When [activityId] matches an existing row (e.g., a planned block), that
  /// row is converted in place and its planned alarm is canceled.
  Future<int> startActivityTimer({
    int? activityId,
    required String title,
    int? taskId,
    int? categoryId,
  }) async {
    final now = DateTime.now();

    await (_db.update(_db.activities)
          ..where((a) => a.endTime.isNull() & a.isPlanned.equals(false)))
        .write(ActivitiesCompanion(endTime: Value(now)));

    if (activityId != null) {
      final existing = await (_db.select(_db.activities)
            ..where((a) => a.id.equals(activityId)))
          .getSingleOrNull();
      if (existing != null) {
        await updateActivity(
          existing.copyWith(
            startTime: now,
            endTime: const Value(null),
            isPlanned: false,
          ),
        );
        return existing.id;
      }
    }

    return createActivity(
      title: title,
      taskId: taskId,
      categoryId: categoryId,
      startTime: now,
      endTime: null,
      isPlanned: false,
    );
  }

  /// Converts a planned [activity] into a completed logged session and cancels its alert.
  Future<void> confirmAndLogActivity(Activity activity) {
    return updateActivity(activity.copyWith(isPlanned: false));
  }

  /// Deletes the activity with [activityId] and cancels any scheduled alert.
  Future<void> deleteActivity(int activityId) async {
    await (_db.delete(_db.activities)..where((a) => a.id.equals(activityId)))
        .go();
    await _notifications.cancelActivityReminder(activityId);
  }
}
