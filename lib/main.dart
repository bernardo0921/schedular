import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/notifications/notification_action_handler.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/core/router/app_router.dart';
import 'package:schedule/core/theme/app_theme.dart';
import 'package:schedule/features/activities/presentation/providers/activity_providers.dart';
import 'package:schedule/features/tasks/presentation/providers/task_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  final notifications = container.read(notificationServiceProvider);
  await notifications.initialize(
    onDidReceiveNotificationResponse: (response) {
      unawaited(
        handleNotificationActionResponse(
          response,
          taskRepository: container.read(taskRepositoryProvider),
          activityRepository: container.read(activityRepositoryProvider),
          notifications: notifications,
        ),
      );
    },
    onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
  );

  final activeTasks = await container
      .read(taskRepositoryProvider)
      .watchAllActiveTasks()
      .first;
  final futurePlannedActivities = await container
      .read(activityRepositoryProvider)
      .watchFuturePlannedActivities()
      .first;

  await notifications.rescheduleAllPendingReminders(activeTasks);
  await notifications.rescheduleAllPlannedActivities(futurePlannedActivities);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ScheduleApp(),
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(() async {
      await notifications.requestPermissions();
      await notifications.rescheduleAllPendingReminders(activeTasks);
      await notifications
          .rescheduleAllPlannedActivities(futurePlannedActivities);
    }());
  });
}

/// Root application widget configured with Riverpod, GoRouter, and Material 3 theme.
class ScheduleApp extends ConsumerWidget {
  const ScheduleApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Schedule',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
