import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/result.dart';
import '../../../../core/presentation/load_status.dart';
import '../../domain/repositories/auth_repository.dart';
import '../auth_form_state.dart';

/// Registration screen logic. Same flow as login; a new account is signed in
/// straight away.
class RegisterCubit extends Cubit<AuthFormState> {
  RegisterCubit(this._repository) : super(const AuthFormState());

  final AuthRepository _repository;

  Future<void> submit({
    required String name,
    required String email,
    required String password,
  }) async {
    if (state.status.isLoading) return;

    emit(const AuthFormState(status: LoadStatus.loading));
    final result = await _repository.register(
      name: name,
      email: email,
      password: password,
    );
    if (isClosed) return;

    emit(switch (result) {
      Ok(:final value) => AuthFormState(
        status: LoadStatus.success,
        user: value,
      ),
      // 409 "email already exists" arrives as ConflictFailure → form error.
      Err(:final failure) => AuthFormState(
        status: LoadStatus.failure,
        failure: failure,
      ),
    });
  }
}
