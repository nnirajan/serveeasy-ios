import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/presentation/load_status.dart';
import '../../domain/repositories/auth_repository.dart';
import '../auth_form_state.dart';

/// Login screen logic. One instance per visit to the screen (factory in DI).
class LoginCubit extends Cubit<AuthFormState> {
  LoginCubit(this._repository) : super(const AuthFormState());

  final AuthRepository _repository;

  /// Forget the last failure (e.g. when the user leaves for register), so
  /// coming back shows a clean form. Ignored while a request is running.
  void clearError() {
    if (state.status.isLoading || state.failure == null) return;
    emit(const AuthFormState());
  }

  /// The form has already passed client-side validation before this is
  /// called; the server validates again.
  Future<void> submit({required String email, required String password}) async {
    // Ignore double taps while a request is in flight.
    if (state.status.isLoading) return;

    emit(const AuthFormState(status: LoadStatus.loading));
    final result = await _repository.login(email: email, password: password);
    if (isClosed) return;

    emit(switch (result) {
      Ok(:final value) => AuthFormState(
        status: LoadStatus.success,
        user: value,
      ),
      Err(:final failure) => AuthFormState(
        status: LoadStatus.failure,
        failure: failure,
      ),
    });
  }
}
