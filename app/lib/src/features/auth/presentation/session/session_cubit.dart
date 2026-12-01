import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/user.dart';
import '../../domain/repositories/auth_repository.dart';

// -----------------------------------------------------------------------------
// State
// -----------------------------------------------------------------------------

/// Who is using the app. The router redirects on every change:
/// unknown → splash, unauthenticated → login, authenticated → main tabs.
sealed class SessionState extends Equatable {
  const SessionState();

  @override
  List<Object?> get props => [];
}

/// App just started; the saved session hasn't been checked yet.
final class SessionUnknown extends SessionState {
  const SessionUnknown();
}

final class SessionAuthenticated extends SessionState {
  const SessionAuthenticated(this.user);

  final User user;

  @override
  List<Object?> get props => [user];
}

/// Why nobody is signed in. The router uses it to decide where to go after
/// the next login (see `AppRouter._redirect`).
enum SignedOutReason {
  /// Not signed in yet this run (cold start, deep link while signed out).
  notSignedIn,

  /// The user tapped "Log out".
  loggedOut,

  /// The server ended the session (refresh token rejected).
  expired,
}

final class SessionUnauthenticated extends SessionState {
  const SessionUnauthenticated({this.reason = SignedOutReason.notSignedIn});

  final SignedOutReason reason;

  /// The login screen shows "Your session has expired" when true.
  bool get expired => reason == SignedOutReason.expired;

  @override
  List<Object?> get props => [reason];
}

// -----------------------------------------------------------------------------
// Cubit
// -----------------------------------------------------------------------------

/// App-wide session state. Lives for the whole app (provided at the root).
class SessionCubit extends Cubit<SessionState> {
  /// [minimumSplash]: the splash stays at least this long, so the brand
  /// screen is seen instead of flashing. Zero by default (tests stay fast);
  /// the app passes 1.5 seconds from DI.
  SessionCubit(this._repository, {this._minimumSplash = Duration.zero})
    : super(const SessionUnknown()) {
    // 401 + refresh rejected anywhere in the app → back to login.
    _expiredSubscription = _repository.sessionExpired.listen(
      (_) => _onSessionExpired(),
    );
  }

  final AuthRepository _repository;
  final Duration _minimumSplash;
  late final StreamSubscription<void> _expiredSubscription;

  /// Splash: check the Keychain for a saved session.
  Future<void> restore() async {
    // Start the Keychain read and the minimum timer TOGETHER, then wait for
    // both: total time = the longer of the two, never their sum.
    final restoring = _repository.restoreSession();
    await Future<void>.delayed(_minimumSplash);
    final user = await restoring;
    if (isClosed) return;
    emit(
      user == null
          ? const SessionUnauthenticated()
          : SessionAuthenticated(user),
    );
  }

  /// Called after a successful login or registration.
  void signedIn(User user) => emit(SessionAuthenticated(user));

  /// Optimistic: the repository clears local state right away (the server
  /// revoke runs in the background), so this completes almost instantly.
  Future<void> logout() async {
    // Only from a signed-in state (ignores a repeated call).
    if (state is! SessionAuthenticated) return;

    await _repository.logout(); // never throws; always clears locally
    if (isClosed) return;
    emit(const SessionUnauthenticated(reason: SignedOutReason.loggedOut));
  }

  Future<void> _onSessionExpired() async {
    // Several requests can fail together; handle the first one only.
    if (state is! SessionAuthenticated) return;
    await _repository.logout(); // tokens are already gone; clear the rest
    if (isClosed) return;
    emit(const SessionUnauthenticated(reason: SignedOutReason.expired));
  }

  /// Cancel the stream subscription, or it would keep this cubit alive
  /// (a leak) and call emit() after close (an error).
  @override
  Future<void> close() async {
    await _expiredSubscription.cancel();
    return super.close();
  }
}
