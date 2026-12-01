import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';

/// TEMPORARY stand-in for screens built in later steps (auth: step 6,
/// services: 7, bookings: 8, map: 10). Delete once every route has a real page.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    required this.title,
    this.actions = const [],
    super.key,
  });

  final String title;

  /// Optional navigation buttons so the route table can be exercised by hand.
  final List<({String label, VoidCallback onPressed})> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.s,
            children: [
              Text(
                '$title — coming soon',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              for (final action in actions)
                OutlinedButton(
                  onPressed: action.onPressed,
                  child: Text(action.label),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
