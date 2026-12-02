import 'package:drift/drift.dart';

import 'categories_table.dart';
import 'tasks_table.dart';

/// Time-tracked or planned activity blocks optionally linked to a task/category.
class Activities extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  IntColumn get taskId => integer()
      .nullable()
      .references(Tasks, #id, onDelete: KeyAction.setNull)();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get startTime => dateTime()();

  /// Null indicates an active running timer.
  DateTimeColumn get endTime => dateTime().nullable()();

  BoolColumn get isPlanned => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().nullable()();
}
