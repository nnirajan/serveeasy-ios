import 'bootstrap.dart';
import 'src/core/env/app_env.dart';

/// Entry point. Config comes from `--dart-define-from-file=env/<name>.json`.
Future<void> main() => bootstrap(AppEnv.fromEnvironment());
