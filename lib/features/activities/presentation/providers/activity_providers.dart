import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule/core/database/database_provider.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/features/activities/data/activity_repository.dart';

/// Provides the [ActivityRepository] backed by [AppDatabase] and [NotificationService].
final activityRepositoryProvider = Provider<ActivityRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final notifications = ref.watch(notificationServiceProvider);
  return ActivityRepository(db, notifications);
});
