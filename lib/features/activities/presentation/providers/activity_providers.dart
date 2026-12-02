import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule/core/database/database_provider.dart';
import 'package:schedule/features/activities/data/activity_repository.dart';

/// Provides the [ActivityRepository] backed by [AppDatabase].
final activityRepositoryProvider = Provider<ActivityRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return ActivityRepository(db);
});
