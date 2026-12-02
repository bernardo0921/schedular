import 'package:material_ui/material_ui.dart';

/// Placeholder screen for the daily schedule timeline tab.
class DailyTimelineScreen extends StatelessWidget {
  const DailyTimelineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Schedule')),
      body: const Center(
        child: Text('Daily Timeline'),
      ),
    );
  }
}
