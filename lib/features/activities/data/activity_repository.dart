import 'package:drift/drift.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/utils/date_time_utils.dart';

/// Repository coordinating Drift persistence for planned and logged activities.
class ActivityRepository {
  ActivityRepository(this._db);

  final AppDatabase _db;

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

  /// Creates a new planned or logged [Activity] and returns its generated id.
  Future<int> createActivity({
    required String title,
    int? taskId,
    int? categoryId,
    required DateTime startTime,
    DateTime? endTime,
    bool isPlanned = false,
    String? notes,
  }) {
    final trimmedNotes = notes?.trim();
    return _db.into(_db.activities).insert(
          ActivitiesCompanion.insert(
            title: title.trim(),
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
  }

  /// Updates an existing [activity].
  Future<void> updateActivity(Activity activity) {
    return _db.update(_db.activities).replace(activity);
  }

  /// Deletes the activity with [activityId].
  Future<void> deleteActivity(int activityId) {
    return (_db.delete(_db.activities)..where((a) => a.id.equals(activityId)))
        .go();
  }
}
