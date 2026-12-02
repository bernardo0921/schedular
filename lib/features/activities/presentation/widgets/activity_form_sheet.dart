import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/theme/app_theme.dart';
import 'package:schedule/core/utils/date_time_utils.dart';
import 'package:schedule/features/activities/presentation/providers/activity_providers.dart';
import 'package:schedule/features/tasks/presentation/providers/task_providers.dart';

/// Modal bottom sheet for creating or editing a planned/logged [Activity].
class ActivityFormSheet extends ConsumerStatefulWidget {
  const ActivityFormSheet({
    super.key,
    this.initialActivity,
    this.initialTitle,
    this.initialTaskId,
    this.initialCategoryId,
    this.initialDate,
    this.initialIsPlanned = true,
  });

  final Activity? initialActivity;
  final String? initialTitle;
  final int? initialTaskId;
  final int? initialCategoryId;
  final DateTime? initialDate;
  final bool initialIsPlanned;

  /// Presents [ActivityFormSheet] as a modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    Activity? activity,
    String? initialTitle,
    int? initialTaskId,
    int? initialCategoryId,
    DateTime? initialDate,
    bool initialIsPlanned = true,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ActivityFormSheet(
        initialActivity: activity,
        initialTitle: initialTitle,
        initialTaskId: initialTaskId,
        initialCategoryId: initialCategoryId,
        initialDate: initialDate,
        initialIsPlanned: initialIsPlanned,
      ),
    );
  }

  @override
  ConsumerState<ActivityFormSheet> createState() => _ActivityFormSheetState();
}

class _ActivityFormSheetState extends ConsumerState<ActivityFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;

  int? _taskId;
  int? _categoryId;
  late bool _isPlanned;
  late DateTime _date;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  String? _timeError;
  bool _isSaving = false;

  bool get _isEditing => widget.initialActivity != null;

  @override
  void initState() {
    super.initState();
    final activity = widget.initialActivity;
    final now = DateTime.now();

    _titleController = TextEditingController(
      text: activity?.title ?? widget.initialTitle ?? '',
    );
    _notesController = TextEditingController(text: activity?.notes ?? '');
    _taskId = activity?.taskId ?? widget.initialTaskId;
    _categoryId = activity?.categoryId ?? widget.initialCategoryId;
    _isPlanned = activity?.isPlanned ?? widget.initialIsPlanned;

    if (activity != null) {
      _date = DateTimeUtils.startOfDay(activity.startTime);
      _startTime = TimeOfDay.fromDateTime(activity.startTime);
      final end = activity.endTime ??
          activity.startTime.add(const Duration(hours: 1));
      _endTime = TimeOfDay.fromDateTime(end);
    } else {
      final baseDate = widget.initialDate ?? now;
      _date = DateTimeUtils.startOfDay(baseDate);
      final startHour = DateTimeUtils.isSameDay(baseDate, now)
          ? (now.hour + 1).clamp(8, 22)
          : 9;
      _startTime = TimeOfDay(hour: startHour, minute: 0);
      _endTime = TimeOfDay(hour: (startHour + 1).clamp(9, 23), minute: 0);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  DateTime _combine(DateTime day, TimeOfDay time) {
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTimeUtils.startOfDay(picked));
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
      _timeError = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    final start = _combine(_date, _startTime);
    final end = _combine(_date, _endTime);
    if (!end.isAfter(start)) {
      setState(() => _timeError = 'End time must be after start time');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(activityRepositoryProvider);
      final title = _titleController.text.trim();
      final notesText = _notesController.text.trim();
      final notes = notesText.isEmpty ? null : notesText;

      if (_isEditing) {
        final updated = widget.initialActivity!.copyWith(
          title: title,
          taskId: Value(_taskId),
          categoryId: Value(_categoryId),
          startTime: start,
          endTime: Value(end),
          isPlanned: _isPlanned,
          notes: Value(notes),
        );
        await repo.updateActivity(updated);
      } else {
        await repo.createActivity(
          title: title,
          taskId: _taskId,
          categoryId: _categoryId,
          startTime: start,
          endTime: end,
          isPlanned: _isPlanned,
          notes: notes,
        );
      }

      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete() async {
    final activity = widget.initialActivity;
    if (activity == null || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(activityRepositoryProvider).deleteActivity(activity.id);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesStreamProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit Time Block' : 'Time-Block Activity',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (_isEditing)
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      tooltip: 'Delete block',
                      onPressed: _isSaving ? null : _delete,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _titleController,
                autofocus: !_isEditing && widget.initialTitle == null,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'What are you scheduling or logging?',
                  counterText: '',
                ),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a title';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'Add context or focus goals...',
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.event_available_outlined),
                    label: Text('Planned'),
                  ),
                  ButtonSegment<bool>(
                    value: false,
                    icon: Icon(Icons.history),
                    label: Text('Logged'),
                  ),
                ],
                selected: {_isPlanned},
                onSelectionChanged: (selection) {
                  setState(() => _isPlanned = selection.first);
                },
              ),
              const SizedBox(height: 12),
              categoriesAsync.when(
                data: (categories) {
                  return DropdownButtonFormField<int?>(
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('No category'),
                      ),
                      for (final category in categories)
                        DropdownMenuItem<int?>(
                          value: category.id,
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: AppTheme.categoryColor(
                                    category.colorHex,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(category.name),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _categoryId = value),
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text('Date'),
                subtitle: Text(DateTimeUtils.relativeDateLabel(_date)),
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickDate,
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(isStart: true),
                      icon: const Icon(Icons.schedule),
                      label: Text('Start: ${_startTime.format(context)}'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickTime(isStart: false),
                      icon: const Icon(Icons.schedule_outlined),
                      label: Text('End: ${_endTime.format(context)}'),
                    ),
                  ),
                ],
              ),
              if (_timeError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _timeError!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _isSaving ? null : _submit,
                child: Text(_isEditing ? 'Save Changes' : 'Save Time Block'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
