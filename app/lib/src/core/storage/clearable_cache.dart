/// A local cache holding the signed-in user's data, wiped on logout.
///
/// Lives in core so the auth feature can clear every feature's cache without
/// importing those features (features depend on core, never on each other).
/// Each cache is registered in DI and passed to `AuthRepositoryImpl`.
abstract interface class ClearableCache {
  Future<void> clear();
}
