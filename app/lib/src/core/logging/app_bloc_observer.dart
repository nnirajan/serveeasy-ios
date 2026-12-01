import 'package:flutter_bloc/flutter_bloc.dart';

import 'app_logger.dart';

/// Cross-cutting behaviour for every Cubit, without a base class.
///
/// - State changes: logged as TYPE names only (e.g. `SessionCubit:
///   SessionUnknown → SessionAuthenticated`). States can hold personal data
///   (a user's email), so their contents are never logged.
/// - Errors: anything a cubit reports via `addError` or throws inside it.
class AppBlocObserver extends BlocObserver {
  AppBlocObserver(this._logger);

  final AppLogger _logger;

  @override
  void onChange(BlocBase<Object?> bloc, Change<Object?> change) {
    super.onChange(bloc, change);
    _logger.debug(
      '${bloc.runtimeType}: '
      '${change.currentState.runtimeType} → ${change.nextState.runtimeType}',
    );
  }

  @override
  void onError(BlocBase<Object?> bloc, Object error, StackTrace stackTrace) {
    _logger.error(
      '${bloc.runtimeType} error',
      error: error,
      stackTrace: stackTrace,
    );
    super.onError(bloc, error, stackTrace);
  }
}
