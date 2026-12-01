import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/routes.dart';
import '../../../../core/validators/validators.dart';
import '../../../../core/widgets/message_banner.dart';
import '../auth_form_state.dart';
import '../session/session_cubit.dart';
import '../widgets/auth_form_layout.dart';
import '../widgets/password_field.dart';
import '../widgets/submit_button.dart';
import 'login_cubit.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

/// Stateful only for things owned by the widget tree: the form key and the
/// text controllers (which must be disposed). Logic lives in [LoginCubit].
class _LoginPageState extends State<LoginPage> {
  /// Not final: replacing it gives the Form fresh field states (see
  /// [_openRegister]).
  var _formKey = GlobalKey<FormState>();

  /// Before the first submit, a field is checked when the user leaves it.
  /// After a failed submit, fields re-check on every keystroke so an error
  /// disappears as soon as it's fixed.
  AutovalidateMode _autovalidate = AutovalidateMode.onUnfocus;
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Leaving for register: keep what the user typed, but clear the errors so
  /// coming back shows a fresh form.
  void _openRegister() {
    context.read<LoginCubit>().clearError(); // server error banner
    setState(() {
      // A new key makes Flutter rebuild the Form and its fields from scratch,
      // which drops their validation messages. The text lives in the
      // controllers, so it survives.
      _formKey = GlobalKey<FormState>();
      _autovalidate = AutovalidateMode.onUnfocus;
    });
    context.push(Routes.register);
  }

  void _submit() {
    // Runs every field's validator; shows messages under invalid fields.
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      return;
    }
    FocusScope.of(context).unfocus(); // hide the keyboard
    context.read<LoginCubit>().submit(
      email: _email.text,
      password: _password.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild only when this one value changes.
    final sessionExpired = context.select(
      (SessionCubit cubit) => switch (cubit.state) {
        SessionUnauthenticated(:final expired) => expired,
        _ => false,
      },
    );

    return BlocConsumer<LoginCubit, AuthFormState>(
      // Side effects (navigation) go in the listener, never in build.
      listenWhen: (previous, current) => current.user != previous.user,
      listener: (context, state) {
        final user = state.user;
        // The router sees the new session and moves to the main tabs.
        if (user != null) context.read<SessionCubit>().signedIn(user);
      },
      builder: (context, state) {
        final loading = state.status.isLoading;
        final formError = state.formError;

        return Form(
          key: _formKey,
          autovalidateMode: _autovalidate,
          child: AuthFormLayout(
            title: 'Welcome back',
            subtitle: 'Log in to book and track your services.',
            children: [
              if (sessionExpired)
                const MessageBanner(
                  'Your session has expired. Please log in again.',
                ),
              TextFormField(
                controller: _email,
                enabled: !loading,
                // Server-side error for this field (e.g. 400).
                forceErrorText: state.fieldErrors['email'],
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                validator: Validators.email,
              ),
              PasswordField(
                controller: _password,
                enabled: !loading,
                serverError: state.fieldErrors['password'],
                autofillHint: AutofillHints.password,
                onSubmitted: _submit,
              ),
              if (formError != null) MessageBanner(formError, isError: true),
              SubmitButton(
                label: 'Log in',
                loadingLabel: 'Logging in',
                loading: loading,
                onPressed: _submit,
              ),
              TextButton(
                // push = ON TOP of login (back button + swipe-back), not go,
                // which would replace login.
                onPressed: loading ? null : _openRegister,
                child: const Text("Don't have an account? Sign up"),
              ),
            ],
          ),
        );
      },
    );
  }
}
