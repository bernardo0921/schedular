import 'package:material_ui/material_ui.dart';

/// Placeholder screen for the task list tab.
class TaskListScreen extends StatelessWidget {
  const TaskListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      body: const Center(
        child: Text('Tasks'),
      ),
    );
  }
}
