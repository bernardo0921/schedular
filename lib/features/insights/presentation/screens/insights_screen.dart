import 'package:material_ui/material_ui.dart';

/// Placeholder screen for the insights and analytics tab.
class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: const Center(
        child: Text('Insights'),
      ),
    );
  }
}
