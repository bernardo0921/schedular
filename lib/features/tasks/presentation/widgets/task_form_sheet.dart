import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/theme/app_theme.dart';
import 'package:schedule/core/utils/date_time_utils.dart';
import 'package:schedule/features/tasks/presentation/providers/task_providers.dart';

/// Modal bottom sheet for creating or editing a [Task].
class TaskFormSheet extends ConsumerStatefulWidget {
  const TaskFormSheet({
    super.key,
    this.initialTask,
  });

  final Task? initialTask;

  /// Presents [TaskFormSheet] as a modal bottom sheet.
  static Future<void> show(BuildContext context, {Task? task}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TaskFormSheet(initialTask: task),
    );
  }

  @override
  ConsumerState<TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends ConsumerState<TaskFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;

  int? _categoryId;
  late int _priority;
  DateTime? _dueAt;
  DateTime? _reminderAt;
  bool _isSaving = false;

  bool get _isEditing => widget.initialTask != null;

  @override
  void initState() {
    super.initState();
    final task = widget.initialTask;
    _titleController = TextEditingController(text: task?.title ?? '');
    _notesController = TextEditingController(text: task?.notes ?? '');
    _categoryId = task?.categoryId;
    _priority = task?.priority ?? 1;
    _dueAt = task?.dueAt;
    _reminderAt = task?.reminderAt;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime? initial) async {
    final now = DateTime.now();
    final seed = initial ?? now;

    final date = await showDatePicker(
      context: context,
      initialDate: seed,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (date == null || !mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(seed),
    );
    if (time == null) return null;

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String _formatDateTime(BuildContext context, DateTime dateTime) {
    final datePart = DateTimeUtils.relativeDateLabel(dateTime);
    final timePart = TimeOfDay.fromDateTime(dateTime).format(context);
    return '$datePart • $timePart';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(taskRepositoryProvider);
      final title = _titleController.text.trim();
      final notesText = _notesController.text.trim();
      final notes = notesText.isEmpty ? null : notesText;

      if (_isEditing) {
        final updated = widget.initialTask!.copyWith(
          title: title,
          notes: Value(notes),
          categoryId: Value(_categoryId),
          priority: _priority,
          dueAt: Value(_dueAt),
          reminderAt: Value(_reminderAt),
        );
        await repo.updateTask(updated);
      } else {
        await repo.createTask(
          title: title,
          notes: notes,
          categoryId: _categoryId,
          priority: _priority,
          dueAt: _dueAt,
          reminderAt: _reminderAt,
        );
      }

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
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Edit Task' : 'New Task',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _titleController,
                autofocus: !_isEditing,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'What needs to get done?',
                ),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a task title';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                maxLines: 3,
                minLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'Add extra details...',
                ),
              ),
              const SizedBox(height: 16),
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
              const SizedBox(height: 16),
              Text(
                'Priority',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment<int>(value: 0, label: Text('Low')),
                  ButtonSegment<int>(value: 1, label: Text('Medium')),
                  ButtonSegment<int>(value: 2, label: Text('High')),
                ],
                selected: {_priority},
                onSelectionChanged: (selection) {
                  setState(() => _priority = selection.first);
                },
              ),
              const SizedBox(height: 16),
              _DatePickerRow(
                icon: Icons.event_outlined,
                label: 'Due date & time',
                valueText: _dueAt == null
                    ? 'Not set'
                    : _formatDateTime(context, _dueAt!),
                hasValue: _dueAt != null,
                onPick: () async {
                  final picked = await _pickDateTime(_dueAt);
                  if (picked != null) setState(() => _dueAt = picked);
                },
                onClear: () => setState(() => _dueAt = null),
              ),
              const SizedBox(height: 8),
              _DatePickerRow(
                icon: Icons.notifications_outlined,
                label: 'Reminder',
                valueText: _reminderAt == null
                    ? 'Not set'
                    : _formatDateTime(context, _reminderAt!),
                hasValue: _reminderAt != null,
                onPick: () async {
                  final picked = await _pickDateTime(_reminderAt ?? _dueAt);
                  if (picked != null) setState(() => _reminderAt = picked);
                },
                onClear: () => setState(() => _reminderAt = null),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _isSaving ? null : _submit,
                child: Text(_isEditing ? 'Save Changes' : 'Create Task'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DatePickerRow extends StatelessWidget {
  const _DatePickerRow({
    required this.icon,
    required this.label,
    required this.valueText,
    required this.hasValue,
    required this.onPick,
    required this.onClear,
  });

  final IconData icon;
  final String label;
  final String valueText;
  final bool hasValue;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(valueText),
      onTap: onPick,
      trailing: hasValue
          ? IconButton(
              icon: const Icon(Icons.clear),
              tooltip: 'Clear $label',
              onPressed: onClear,
            )
          : const Icon(Icons.chevron_right),
    );
  }
}
