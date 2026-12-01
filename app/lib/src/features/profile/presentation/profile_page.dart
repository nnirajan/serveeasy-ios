import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../auth/presentation/session/session_cubit.dart';

/// Profile tab: who is signed in, and logout.
///
/// No cubit of its own: the user comes from the app-wide [SessionCubit], and
/// logout is a session action. After logout the router sees
/// `SessionUnauthenticated` and moves to the login screen by itself.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    // Brief-style rule: destructive actions ask first.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text(
          "You'll need to log in again to see your bookings.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    // `context.mounted`: the page may be gone after the await.
    if (confirmed == true && context.mounted) {
      await context.read<SessionCubit>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild only if the signed-in user changes.
    final user = context.select(
      (SessionCubit cubit) => switch (cubit.state) {
        SessionAuthenticated(:final user) => user,
        _ => null,
      },
    );
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: user == null
          // Only for the instant between logout and the redirect.
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.l),
              children: [
                // Initials avatar; decorative (the name is read below).
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: Text(
                      _initials(user.name),
                      style: text.headlineSmall?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                Text(
                  user.name,
                  style: text.titleLarge,
                  textAlign: TextAlign.center,
                ),
                Text(
                  user.email,
                  style: text.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                // Logout is optimistic (instant), so no loading state here.
                OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context),
                  icon: const Icon(Icons.logout),
                  label: const Text('Log out'),
                ),
              ],
            ),
    );
  }

  /// "Nirajan Shrestha" → "NS", "demo" → "D".
  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}
