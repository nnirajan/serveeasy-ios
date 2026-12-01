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
import 'register_cubit.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();

  /// Same behaviour as login: check a field when leaving it; after a failed
  /// submit, re-check on every keystroke so errors clear once fixed.
  AutovalidateMode _autovalidate = AutovalidateMode.onUnfocus;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      return;
    }
    FocusScope.of(context).unfocus();
    context.read<RegisterCubit>().submit(
      name: _name.text,
      email: _email.text,
      password: _password.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RegisterCubit, AuthFormState>(
      listenWhen: (previous, current) => current.user != previous.user,
      listener: (context, state) {
        final user = state.user;
        // New accounts are signed in straight away → router opens the tabs.
        if (user != null) context.read<SessionCubit>().signedIn(user);
      },
      builder: (context, state) {
        final loading = state.status.isLoading;
        final formError = state.formError;

        return Form(
          key: _formKey,
          autovalidateMode: _autovalidate,
          child: AuthFormLayout(
            title: 'Create your account',
            subtitle: 'Book trusted local services in a few taps.',
            children: [
              TextFormField(
                controller: _name,
                enabled: !loading,
                forceErrorText: state.fieldErrors['name'],
                decoration: const InputDecoration(labelText: 'Full name'),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                validator: (value) =>
                    Validators.required(value, message: 'Enter your name.'),
              ),
              TextFormField(
                controller: _email,
                enabled: !loading,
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
                // iOS suggests a strong password for new accounts.
                autofillHint: AutofillHints.newPassword,
                helperText:
                    'At least ${Validators.minPasswordLength} characters.',
                onSubmitted: _submit,
              ),
              // e.g. 409 "An account with this email already exists."
              if (formError != null) MessageBanner(formError, isError: true),
              SubmitButton(
                label: 'Create account',
                loadingLabel: 'Creating account',
                loading: loading,
                onPressed: _submit,
              ),
              TextButton(
                // Back to the login screen underneath. If register was opened
                // directly (deep link), there's nothing to pop → go to login.
                onPressed: loading
                    ? null
                    : () => context.canPop()
                          ? context.pop()
                          : context.go(Routes.login),
                child: const Text('Already have an account? Log in'),
              ),
            ],
          ),
        );
      },
    );
  }
}
