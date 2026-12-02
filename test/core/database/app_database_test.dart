import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule/core/database/app_database.dart';

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = createTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  group('AppDatabase', () {
    test('seeds 5 default categories on creation with distinct colors', () async {
      final categories = await db.select(db.categories).get();

      expect(categories, hasLength(5));
      expect(
        categories.map((c) => c.name),
        orderedEquals(['Work', 'Personal', 'Study', 'Health', 'Errands']),
      );

      final colors = categories.map((c) => c.colorHex).toSet();
      expect(colors, hasLength(5));
    });

    test('creates Tasks table with defaults and nullable FK setNull', () async {
      final category = (await db.select(db.categories).get()).first;

      final taskId = await db.into(db.tasks).insert(
            TasksCompanion.insert(
              title: 'Write unit tests',
              categoryId: Value(category.id),
            ),
          );

      var task = await (db.select(db.tasks)
            ..where((t) => t.id.equals(taskId)))
          .getSingle();

      expect(task.title, 'Write unit tests');
      expect(task.priority, 1);
      expect(task.isCompleted, isFalse);
      expect(task.categoryId, category.id);
      expect(task.createdAt, isNotNull);

      await (db.delete(db.categories)
            ..where((c) => c.id.equals(category.id)))
          .go();

      task = await (db.select(db.tasks)
            ..where((t) => t.id.equals(taskId)))
          .getSingle();
      expect(task.categoryId, isNull);
    });

    test('creates Activities table with defaults and nullable FKs setNull',
        () async {
      final category = (await db.select(db.categories).get()).first;
      final taskId = await db.into(db.tasks).insert(
            TasksCompanion.insert(
              title: 'Linked task',
              categoryId: Value(category.id),
            ),
          );

      final start = DateTime(2026, 12, 2, 9, 0);
      final activityId = await db.into(db.activities).insert(
            ActivitiesCompanion.insert(
              title: 'Deep focus session',
              taskId: Value(taskId),
              categoryId: Value(category.id),
              startTime: start,
            ),
          );

      var activity = await (db.select(db.activities)
            ..where((a) => a.id.equals(activityId)))
          .getSingle();

      expect(activity.title, 'Deep focus session');
      expect(activity.taskId, taskId);
      expect(activity.categoryId, category.id);
      expect(activity.startTime, start);
      expect(activity.endTime, isNull);
      expect(activity.isPlanned, isFalse);

      await (db.delete(db.tasks)..where((t) => t.id.equals(taskId))).go();
      await (db.delete(db.categories)
            ..where((c) => c.id.equals(category.id)))
          .go();

      activity = await (db.select(db.activities)
            ..where((a) => a.id.equals(activityId)))
          .getSingle();
      expect(activity.taskId, isNull);
      expect(activity.categoryId, isNull);
    });
  });
}
