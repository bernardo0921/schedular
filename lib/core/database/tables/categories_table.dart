import 'package:drift/drift.dart';

/// Categories for organizing tasks and time-tracked activities.
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  IntColumn get colorHex => integer()();
  TextColumn get iconName => text().nullable()();
}
