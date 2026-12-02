import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/notifications/notification_service.dart';
import 'package:schedule/core/router/app_router.dart';
import 'package:schedule/core/theme/app_theme.dart';
import 'package:schedule/features/tasks/presentation/providers/task_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  final notifications = container.read(notificationServiceProvider);
  await notifications.initialize();
  final activeTasks = await container
      .read(taskRepositoryProvider)
      .watchAllActiveTasks()
      .first;
  await notifications.rescheduleAllPendingReminders(activeTasks);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ScheduleApp(),
    ),
  );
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
