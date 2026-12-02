import 'package:drift/native.dart';
import 'package:schedule/core/database/app_database.dart';

/// Creates an isolated in-memory [AppDatabase] for unit and widget tests.
AppDatabase createTestDatabase() {
  return AppDatabase(NativeDatabase.memory());
}
