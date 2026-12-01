/// Progress of one async operation, used as a FIELD inside feature states
/// (composition, not a base class — see decision 39):
///
/// ```dart
/// class LoginState { final LoadStatus status; final AppFailure? failure; }
/// ```
enum LoadStatus {
  initial,
  loading,
  success,
  failure;

  bool get isLoading => this == LoadStatus.loading;
}
