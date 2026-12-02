import 'package:material_ui/material_ui.dart';

/// Placeholder screen for the activity tracker tab.
class ActivityTrackerScreen extends StatelessWidget {
  const ActivityTrackerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Activities')),
      body: const Center(
        child: Text('Activity Tracker'),
      ),
    );
  }
}
