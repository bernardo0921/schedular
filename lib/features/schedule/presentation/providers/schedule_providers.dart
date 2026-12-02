import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/utils/date_time_utils.dart';
import 'package:schedule/features/activities/presentation/providers/activity_providers.dart';
import 'package:schedule/features/tasks/presentation/providers/task_providers.dart';

/// Holds the currently selected calendar date normalized to midnight (`00:00:00`).
class SelectedScheduleDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTimeUtils.startOfDay(DateTime.now());

  /// Selects the calendar day of [date] normalized to midnight.
  void selectDate(DateTime date) {
    state = DateTimeUtils.startOfDay(date);
  }

  /// Resets the selected date to today normalized to midnight.
  void goToToday() {
    state = DateTimeUtils.startOfDay(DateTime.now());
  }

  /// Shifts the selected date by [days] calendar days without DST drift.
  void shiftDays(int days) {
    state = DateTime(state.year, state.month, state.day + days);
  }
}

final selectedScheduleDateProvider =
    NotifierProvider<SelectedScheduleDateNotifier, DateTime>(
  SelectedScheduleDateNotifier.new,
);

/// Emits the current timestamp immediately and refreshes every 30 seconds.
final currentTimeProvider = StreamProvider<DateTime>((ref) {
  final controller = StreamController<DateTime>();
  controller.add(DateTime.now());
  final timer = Timer.periodic(const Duration(seconds: 30), (_) {
    if (!controller.isClosed) {
      controller.add(DateTime.now());
    }
  });
  ref.onDispose(() {
    timer.cancel();
    controller.close();
  });
  return controller.stream;
});

/// A planned or logged activity block annotated with overlap metadata.
@immutable
class TimelineBlock {
  const TimelineBlock({
    required this.activity,
    required this.hasOverlap,
  });

  final Activity activity;
  final bool hasOverlap;

  DateTime get startTime => activity.startTime;
  DateTime? get endTime => activity.endTime;
  bool get isPlanned => activity.isPlanned;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimelineBlock &&
          runtimeType == other.runtimeType &&
          activity == other.activity &&
          hasOverlap == other.hasOverlap;

  @override
  int get hashCode => Object.hash(activity, hasOverlap);
}

/// Immutable state combining due tasks and timeline blocks for a single day.
@immutable
class DailyScheduleState {
  DailyScheduleState({
    required DateTime date,
    required List<Task> dueTasks,
    required List<TimelineBlock> timelineBlocks,
  })  : date = DateTimeUtils.startOfDay(date),
        dueTasks = List<Task>.unmodifiable(dueTasks),
        timelineBlocks = List<TimelineBlock>.unmodifiable(timelineBlocks);

  final DateTime date;
  final List<Task> dueTasks;
  final List<TimelineBlock> timelineBlocks;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyScheduleState &&
          runtimeType == other.runtimeType &&
          date == other.date &&
          listEquals(dueTasks, other.dueTasks) &&
          listEquals(timelineBlocks, other.timelineBlocks);

  @override
  int get hashCode => Object.hash(
        date,
        Object.hashAll(dueTasks),
        Object.hashAll(timelineBlocks),
      );
}

/// Dot indicator metadata for a single calendar day in the week strip.
@immutable
class DayScheduleIndicator {
  const DayScheduleIndicator({
    this.hasTasks = false,
    this.hasActivities = false,
  });

  final bool hasTasks;
  final bool hasActivities;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DayScheduleIndicator &&
          runtimeType == other.runtimeType &&
          hasTasks == other.hasTasks &&
          hasActivities == other.hasActivities;

  @override
  int get hashCode => Object.hash(hasTasks, hasActivities);
}

/// Sorts [activities] chronologically by `startTime` and flags intersecting blocks.
List<TimelineBlock> buildTimelineBlocks(
  List<Activity> activities, {
  DateTime? now,
}) {
  if (activities.isEmpty) return const [];

  final sorted = List<Activity>.of(activities)
    ..sort((a, b) {
      final startCmp = a.startTime.compareTo(b.startTime);
      if (startCmp != 0) return startCmp;
      final aEnd = a.endTime;
      final bEnd = b.endTime;
      if (aEnd != null && bEnd != null) {
        final endCmp = aEnd.compareTo(bEnd);
        if (endCmp != 0) return endCmp;
      } else if (aEnd == null && bEnd != null) {
        return 1;
      } else if (aEnd != null && bEnd == null) {
        return -1;
      }
      return a.id.compareTo(b.id);
    });

  final referenceNow = now ?? DateTime.now();
  DateTime effectiveEnd(Activity activity) {
    final end = activity.endTime;
    if (end != null) return end;
    return referenceNow.isAfter(activity.startTime)
        ? referenceNow
        : activity.startTime;
  }

  final hasOverlap = List<bool>.filled(sorted.length, false);
  for (var i = 0; i < sorted.length; i++) {
    final endI = effectiveEnd(sorted[i]);
    for (var j = i + 1; j < sorted.length; j++) {
      // Sorted by startTime: once j starts at or after i ends, no later block overlaps i.
      if (!sorted[j].startTime.isBefore(endI)) break;
      hasOverlap[i] = true;
      hasOverlap[j] = true;
    }
  }

  return [
    for (var i = 0; i < sorted.length; i++)
      TimelineBlock(activity: sorted[i], hasOverlap: hasOverlap[i]),
  ];
}

/// Merges [tasksForDate] with [overdueTasks] when viewing today, sorted chronologically.
List<Task> combineDueTasks({
  required DateTime selectedDate,
  required List<Task> tasksForDate,
  required List<Task> overdueTasks,
  DateTime? now,
}) {
  final isToday = DateTimeUtils.isSameDay(selectedDate, now ?? DateTime.now());
  final byId = <int, Task>{};

  if (isToday) {
    for (final task in overdueTasks) {
      byId[task.id] = task;
    }
  }
  for (final task in tasksForDate) {
    byId[task.id] = task;
  }

  final merged = byId.values.toList()
    ..sort((a, b) {
      final aDue = a.dueAt;
      final bDue = b.dueAt;
      if (aDue != null && bDue != null) {
        final dueCmp = aDue.compareTo(bDue);
        if (dueCmp != 0) return dueCmp;
      }
      final priorityCmp = b.priority.compareTo(a.priority);
      if (priorityCmp != 0) return priorityCmp;
      return a.id.compareTo(b.id);
    });

  return merged;
}

/// Watches tasks and activities for [selectedScheduleDateProvider] as [DailyScheduleState].
final dailyScheduleProvider = StreamProvider<DailyScheduleState>((ref) {
  final selectedDate = ref.watch(selectedScheduleDateProvider);
  final taskRepo = ref.watch(taskRepositoryProvider);
  final activityRepo = ref.watch(activityRepositoryProvider);

  final now = DateTime.now();
  final isToday = DateTimeUtils.isSameDay(selectedDate, now);

  final tasksStream = taskRepo.watchTasksForDate(selectedDate);
  final overdueStream = isToday
      ? taskRepo.watchOverdueTasks(now)
      : Stream<List<Task>>.value(const []);
  final activitiesStream = activityRepo.watchActivitiesForDate(selectedDate);

  return _combineLatest3<List<Task>, List<Task>, List<Activity>,
      DailyScheduleState>(
    tasksStream,
    overdueStream,
    activitiesStream,
    (dueTasks, overdueTasks, activities) => DailyScheduleState(
      date: selectedDate,
      dueTasks: combineDueTasks(
        selectedDate: selectedDate,
        tasksForDate: dueTasks,
        overdueTasks: overdueTasks,
        now: DateTime.now(),
      ),
      timelineBlocks: buildTimelineBlocks(activities),
    ),
  );
});

/// Watches day-level task and activity dot indicators for the 7-day week starting at [weekStart].
final weekScheduleIndicatorsProvider = StreamProvider.family<
    Map<DateTime, DayScheduleIndicator>, DateTime>((ref, weekStart) {
  final start = DateTimeUtils.startOfDay(weekStart);
  final end = DateTime(start.year, start.month, start.day + 6);
  final taskRepo = ref.watch(taskRepositoryProvider);
  final activityRepo = ref.watch(activityRepositoryProvider);

  final now = DateTime.now();
  final today = DateTimeUtils.startOfDay(now);
  final includesToday = !today.isBefore(start) && !today.isAfter(end);

  return _combineLatest3<List<Task>, List<Task>, List<Activity>,
      Map<DateTime, DayScheduleIndicator>>(
    taskRepo.watchTasksInRange(start, end),
    includesToday
        ? taskRepo.watchOverdueTasks(now)
        : Stream<List<Task>>.value(const []),
    activityRepo.watchActivitiesInRange(start, end),
    (tasks, overdueTasks, activities) {
      final taskDays = <DateTime>{};
      for (final task in tasks) {
        final due = task.dueAt;
        if (due != null) {
          taskDays.add(DateTimeUtils.startOfDay(due));
        }
      }
      if (includesToday && overdueTasks.isNotEmpty) {
        taskDays.add(today);
      }

      final activityDays = <DateTime>{};
      for (final activity in activities) {
        final actStart = DateTimeUtils.startOfDay(activity.startTime);
        final actEnd = activity.endTime != null
            ? DateTimeUtils.startOfDay(activity.endTime!)
            : actStart;
        for (var i = 0; i < 7; i++) {
          final day = DateTime(start.year, start.month, start.day + i);
          final dayEnd = DateTimeUtils.endOfDay(day);
          final overlapsDay = activity.endTime == null
              ? DateTimeUtils.isSameDay(activity.startTime, day)
              : (!activity.startTime.isAfter(dayEnd) &&
                  activity.endTime!.isAfter(day));
          if (overlapsDay ||
              (!day.isBefore(actStart) &&
                  !day.isAfter(actEnd) &&
                  activity.endTime == activity.startTime)) {
            activityDays.add(day);
          }
        }
      }

      final result = <DateTime, DayScheduleIndicator>{};
      for (var i = 0; i < 7; i++) {
        final day = DateTime(start.year, start.month, start.day + i);
        final hasTasks = taskDays.contains(day);
        final hasActivities = activityDays.contains(day);
        if (hasTasks || hasActivities) {
          result[day] = DayScheduleIndicator(
            hasTasks: hasTasks,
            hasActivities: hasActivities,
          );
        }
      }
      return result;
    },
  );
});

Stream<R> _combineLatest3<A, B, C, R>(
  Stream<A> streamA,
  Stream<B> streamB,
  Stream<C> streamC,
  R Function(A a, B b, C c) combiner,
) {
  late StreamController<R> controller;
  StreamSubscription<A>? subA;
  StreamSubscription<B>? subB;
  StreamSubscription<C>? subC;

  A? latestA;
  B? latestB;
  C? latestC;
  var hasA = false;
  var hasB = false;
  var hasC = false;
  var doneCount = 0;

  void emitIfReady() {
    if (hasA && hasB && hasC && !controller.isClosed) {
      controller.add(combiner(latestA as A, latestB as B, latestC as C));
    }
  }

  void handleDone() {
    doneCount++;
    if (doneCount == 3 && !controller.isClosed) {
      controller.close();
    }
  }

  controller = StreamController<R>(
    onListen: () {
      subA = streamA.listen(
        (value) {
          latestA = value;
          hasA = true;
          emitIfReady();
        },
        onError: controller.addError,
        onDone: handleDone,
      );
      subB = streamB.listen(
        (value) {
          latestB = value;
          hasB = true;
          emitIfReady();
        },
        onError: controller.addError,
        onDone: handleDone,
      );
      subC = streamC.listen(
        (value) {
          latestC = value;
          hasC = true;
          emitIfReady();
        },
        onError: controller.addError,
        onDone: handleDone,
      );
    },
    onCancel: () async {
      await Future.wait([
        if (subA != null) subA!.cancel(),
        if (subB != null) subB!.cancel(),
        if (subC != null) subC!.cancel(),
      ]);
    },
  );

  return controller.stream;
}
