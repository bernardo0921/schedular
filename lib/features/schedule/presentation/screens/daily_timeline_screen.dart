import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/theme/app_theme.dart';
import 'package:schedule/core/utils/date_time_utils.dart';
import 'package:schedule/features/activities/presentation/providers/activity_providers.dart';
import 'package:schedule/features/activities/presentation/widgets/activity_form_sheet.dart';
import 'package:schedule/features/schedule/presentation/providers/schedule_providers.dart';
import 'package:schedule/features/schedule/presentation/widgets/day_strip_calendar.dart';
import 'package:schedule/features/schedule/presentation/widgets/time_block_slot.dart';
import 'package:schedule/features/tasks/presentation/providers/task_providers.dart';

/// Unified daily schedule view combining due tasks and planned/logged time blocks.
class DailyTimelineScreen extends ConsumerStatefulWidget {
  const DailyTimelineScreen({super.key});

  @override
  ConsumerState<DailyTimelineScreen> createState() =>
      _DailyTimelineScreenState();
}

class _DailyTimelineScreenState extends ConsumerState<DailyTimelineScreen> {
  bool _tasksExpanded = true;

  @override
  Widget build(BuildContext context) {
    final selectedDate = ref.watch(selectedScheduleDateProvider);
    final scheduleAsync = ref.watch(dailyScheduleProvider);
    final categoriesAsync = ref.watch(categoriesStreamProvider);
    final currentTime = ref.watch(currentTimeProvider).value ?? DateTime.now();

    final categoryMap = <int, Category>{
      for (final category in categoriesAsync.value ?? <Category>[])
        category.id: category,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Schedule'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_alarm_outlined),
            tooltip: 'Add time block',
            onPressed: () => ActivityFormSheet.show(
              context,
              initialDate: selectedDate,
              initialIsPlanned: true,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          const DayStripCalendar(),
          const Divider(height: 1),
          Expanded(
            child: scheduleAsync.when(
              data: (schedule) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                  children: [
                    _TasksDueSection(
                      dueTasks: schedule.dueTasks,
                      categoryMap: categoryMap,
                      expanded: _tasksExpanded,
                      onToggleExpanded: () {
                        setState(() => _tasksExpanded = !_tasksExpanded);
                      },
                      onToggleTask: (taskId) => ref
                          .read(taskRepositoryProvider)
                          .toggleTaskCompletion(taskId),
                      onTimeBlockTask: (task) => ActivityFormSheet.show(
                        context,
                        initialTitle: task.title,
                        initialTaskId: task.id,
                        initialCategoryId: task.categoryId,
                        initialDate: schedule.date,
                        initialIsPlanned: true,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _TimelineHeader(blockCount: schedule.timelineBlocks.length),
                    const SizedBox(height: 10),
                    if (schedule.timelineBlocks.isEmpty)
                      _EmptyTimelineCard(
                        onPlanBlock: () => ActivityFormSheet.show(
                          context,
                          initialDate: schedule.date,
                          initialIsPlanned: true,
                        ),
                      )
                    else
                      for (var i = 0;
                          i < schedule.timelineBlocks.length;
                          i++) ...[
                        TimeBlockSlot(
                          block: schedule.timelineBlocks[i],
                          category: schedule.timelineBlocks[i].activity
                                      .categoryId ==
                                  null
                              ? null
                              : categoryMap[schedule
                                  .timelineBlocks[i].activity.categoryId],
                          currentTime: currentTime,
                          onTap: () => ActivityFormSheet.show(
                            context,
                            activity: schedule.timelineBlocks[i].activity,
                          ),
                          onConfirmAndLog: () => ref
                              .read(activityRepositoryProvider)
                              .confirmAndLogActivity(
                                schedule.timelineBlocks[i].activity,
                              ),
                        ),
                        if (i < schedule.timelineBlocks.length - 1)
                          const SizedBox(height: 10),
                      ],
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Error loading schedule: $error'),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => ActivityFormSheet.show(
          context,
          initialDate: selectedDate,
          initialIsPlanned: true,
        ),
        tooltip: 'Plan time block',
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _TasksDueSection extends StatelessWidget {
  const _TasksDueSection({
    required this.dueTasks,
    required this.categoryMap,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onToggleTask,
    required this.onTimeBlockTask,
  });

  final List<Task> dueTasks;
  final Map<int, Category> categoryMap;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<int> onToggleTask;
  final ValueChanged<Task> onTimeBlockTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onToggleExpanded,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.task_alt,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Tasks Due',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${dueTasks.length}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              const SizedBox(height: 8),
              if (dueTasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: Text(
                    'No tasks due on this day.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (var i = 0; i < dueTasks.length; i++) ...[
                  _DueTaskRow(
                    task: dueTasks[i],
                    category: dueTasks[i].categoryId == null
                        ? null
                        : categoryMap[dueTasks[i].categoryId],
                    onToggleComplete: () => onToggleTask(dueTasks[i].id),
                    onTimeBlock: () => onTimeBlockTask(dueTasks[i]),
                  ),
                  if (i < dueTasks.length - 1) const Divider(height: 8),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

class _DueTaskRow extends StatelessWidget {
  const _DueTaskRow({
    required this.task,
    required this.category,
    required this.onToggleComplete,
    required this.onTimeBlock,
  });

  final Task task;
  final Category? category;
  final VoidCallback onToggleComplete;
  final VoidCallback onTimeBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dueAt = task.dueAt;
    final isOverdue = dueAt != null &&
        !task.isCompleted &&
        DateTimeUtils.relativeDateLabel(dueAt) == 'Overdue';

    return Row(
      children: [
        Checkbox(
          value: task.isCompleted,
          onChanged: (_) => onToggleComplete(),
        ),
        if (category != null) ...[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: AppTheme.categoryColor(category!.colorHex),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (dueAt != null)
                Text(
                  '${DateTimeUtils.relativeDateLabel(dueAt)} • ${TimeOfDay.fromDateTime(dueAt).format(context)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isOverdue
                        ? colorScheme.error
                        : colorScheme.onSurfaceVariant,
                    fontWeight: isOverdue ? FontWeight.w600 : null,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        TextButton.icon(
          onPressed: onTimeBlock,
          icon: const Icon(Icons.schedule_send_outlined, size: 16),
          label: const Text('Time-Block'),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          ),
        ),
      ],
    );
  }
}

class _TimelineHeader extends StatelessWidget {
  const _TimelineHeader({required this.blockCount});

  final int blockCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          Icons.view_agenda_outlined,
          size: 18,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Text(
          'Timeline',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$blockCount ${blockCount == 1 ? 'block' : 'blocks'}',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _EmptyTimelineCard extends StatelessWidget {
  const _EmptyTimelineCard({required this.onPlanBlock});

  final VoidCallback onPlanBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_view_day_outlined,
              size: 40,
              color: colorScheme.outline,
            ),
            const SizedBox(height: 10),
            Text(
              'No planned blocks or logged activities for this day.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onPlanBlock,
              icon: const Icon(Icons.add),
              label: const Text('Plan Time Block'),
            ),
          ],
        ),
      ),
    );
  }
}
