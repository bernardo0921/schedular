import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/activities_table.dart';
import 'tables/categories_table.dart';
import 'tables/tasks_table.dart';

part 'app_database.g.dart';

/// Local SQLite database powered by Drift.
@DriftDatabase(tables: [Categories, Tasks, Activities])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await batch((batch) {
            batch.insertAll(categories, _defaultCategories);
          });
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'schedular_db');
  }

  static final List<CategoriesCompanion> _defaultCategories = [
    CategoriesCompanion.insert(
      name: 'Work',
      colorHex: 0xFF2196F3, // Material Blue
      iconName: const Value('work'),
    ),
    CategoriesCompanion.insert(
      name: 'Personal',
      colorHex: 0xFF9C27B0, // Material Purple
      iconName: const Value('person'),
    ),
    CategoriesCompanion.insert(
      name: 'Study',
      colorHex: 0xFF3F51B5, // Material Indigo
      iconName: const Value('school'),
    ),
    CategoriesCompanion.insert(
      name: 'Health',
      colorHex: 0xFF4CAF50, // Material Green
      iconName: const Value('favorite'),
    ),
    CategoriesCompanion.insert(
      name: 'Errands',
      colorHex: 0xFFFF9800, // Material Orange
      iconName: const Value('shopping_bag'),
    ),
  ];
}
