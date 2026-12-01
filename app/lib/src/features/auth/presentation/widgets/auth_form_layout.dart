import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_spacing.dart';

/// Shared layout for the login and register screens.
class AuthFormLayout extends StatelessWidget {
  const AuthFormLayout({
    required this.title,
    required this.subtitle,
    required this.children,
    super.key,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      // Only when there's a screen underneath (register on top of login):
      // the AppBar then shows a back arrow automatically. Login, the root,
      // gets no empty bar.
      appBar: context.canPop() ? AppBar() : null,
      body: SafeArea(
        child: Center(
          // Scrolls when the keyboard is up or with large Dynamic Type.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: ConstrainedBox(
              // Readable width on iPad.
              constraints: const BoxConstraints(maxWidth: 420),
              // iOS Password AutoFill for the fields inside.
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.m,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: text.headlineMedium),
                    ),
                    Text(subtitle, style: text.bodyLarge),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
