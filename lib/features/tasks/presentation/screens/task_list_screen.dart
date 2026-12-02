import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/features/tasks/presentation/providers/task_providers.dart';
import 'package:schedule/features/tasks/presentation/widgets/task_form_sheet.dart';
import 'package:schedule/features/tasks/presentation/widgets/task_tile.dart';

/// Displays filterable tasks with completion toggles, swipe-to-delete, and creation.
class TaskListScreen extends ConsumerWidget {
  const TaskListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeFilter = ref.watch(taskFilterProvider);
    final tasksAsync = ref.watch(filteredTasksProvider);
    final categoriesAsync = ref.watch(categoriesStreamProvider);

    final categoryMap = <int, Category>{
      for (final category in categoriesAsync.value ?? <Category>[])
        category.id: category,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                for (final filter in TaskFilter.values) ...[
                  FilterChip(
                    label: Text(filter.label),
                    selected: activeFilter == filter,
                    onSelected: (_) =>
                        ref.read(taskFilterProvider.notifier).setFilter(filter),
                  ),
                  if (filter != TaskFilter.values.last)
                    const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: tasksAsync.when(
              data: (tasks) {
                if (tasks.isEmpty) {
                  return _EmptyTasksView(filter: activeFilter);
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                  itemCount: tasks.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final task = tasks[index];
                    final category = task.categoryId == null
                        ? null
                        : categoryMap[task.categoryId];

                    return Dismissible(
                      key: ValueKey('task_${task.id}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          Icons.delete_outline,
                          color:
                              Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                      onDismissed: (_) async {
                        final repo = ref.read(taskRepositoryProvider);
                        await repo.deleteTask(task.id);
                        if (!context.mounted) return;
                        final messenger = ScaffoldMessenger.of(context);
                        messenger.clearSnackBars();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Deleted "${task.title}"'),
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () => repo.restoreTask(task),
                            ),
                          ),
                        );
                      },
                      child: TaskTile(
                        task: task,
                        category: category,
                        onToggleComplete: () => ref
                            .read(taskRepositoryProvider)
                            .toggleTaskCompletion(task.id),
                        onTap: () => TaskFormSheet.show(context, task: task),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Error loading tasks: $error'),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => TaskFormSheet.show(context),
        tooltip: 'Add task',
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _EmptyTasksView extends StatelessWidget {
  const _EmptyTasksView({required this.filter});

  final TaskFilter filter;

  @override
  Widget build(BuildContext context) {
    final message = switch (filter) {
      TaskFilter.all => 'No active tasks yet. Tap + to create one.',
      TaskFilter.today => 'No tasks due today.',
      TaskFilter.upcoming => 'No upcoming tasks scheduled.',
      TaskFilter.completed => 'No completed tasks yet.',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.task_alt,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
