# Architecture & technology decisions

One line per decision + the reason. This becomes the README architecture write-up and interview notes.
Principle: follow **industry best practice** (Flutter/Apple official guidance, Very Good Ventures / Bloc library conventions).
The author's EB Pearls clean-architecture template is a *reference*, not a rule — we deviate where best practice is better.

| # | Decision | Why | Alternatives considered |
|---|---|---|---|
| 1 | Flutter **3.50.1 pinned via fvm** (`.fvmrc`) | Reproducible builds; isolates from other projects on older SDKs | Global SDK (drifts per machine) |
| 2 | Monorepo: `app/` (Flutter) + `mock_server/` (Dart) | One clone, contract lives next to the client | Separate repos |
| 3 | **flutter_bloc — Cubit only** (no event-based Bloc); search debounce done with a `Timer` inside the cubit | Explicit, testable states (`bloc_test`); methods instead of events = less boilerplate, maps to an iOS ViewModel; author's chosen convention | Bloc with event transformers (more ceremony), Riverpod, Provider |
| 4 | **Feature-first clean layers**: `features/<f>/{data,domain,presentation}` + `core/` | Brief requires presentation/domain/data; features stay independently deletable/testable | Layer-first folders (scatter a feature over the tree) |
| 5 | Dependency direction: presentation → domain ← data. Domain has **no Flutter/Dio imports** | Business rules unit-testable without platform; data source swappable | — |
| 6 | **Dart 3 `sealed class Result<T>`** + sealed `AppFailure` | Exhaustive `switch`, no dependency, idiomatic Dart 3 | fpdart `TaskEither` (extra concept + dep) |
| 7 | **get_it** with manual registration in one `injector.dart`; constructor injection everywhere | Explicit, readable, no codegen; fakes injected in tests | injectable (codegen hides wiring for ~15 deps) |
| 8 | **go_router** | Official, URL-based → deep link `serveeasy://bookings/:id` maps 1:1; ShellRoute for tabs | auto_route (codegen) |
| 9 | **Dio** + interceptors: auth header, **QueuedInterceptor refresh** (single-flight), error mapping, redacting logging | One place for cross-cutting concerns; queued refresh prevents refresh storms | http package |
| 10 | Env via `--dart-define-from-file=env/mock.json` | Brief allows it; no Xcode scheme/flavor plumbing; real API = different file | Flavors (heavier) |
| 11 | **Mock backend = small local Dart `shelf` server**, kept lean (brief §1: "no backend to build"; local server is an allowed option) — in-memory data, real WebSocket, `/admin` helpers, `?fail=` for 500 | Only option where the real Dio stack, 401→refresh and WS reconnect/backoff actually run in the demo; base-URL switch is genuine | In-app fake repository (interceptors/WS not exercised), Mockoon/json-server (no WS, no 409 logic) |
| 12 | Token storage = **own Swift Keychain module** (`kSecClassGenericPassword`, `AfterFirstUnlockThisDeviceOnly`), wipe on first launch after reinstall | Brief requirement; Keychain survives reinstall so stale tokens must be cleared | flutter_secure_storage (not allowed) |
| 13 | **Pigeon** for typed host APIs; `FlutterEventChannel` for streams (location, push events) | Type-safe generated Swift/Dart, typed `FlutterError` codes | Hand-written MethodChannel strings |
| 14 | Native **MKMapView** via `FlutterPlatformViewFactory` → `UiKitView`, per-view channel for pins/taps | Brief requirement (20 pts native) | google_maps_flutter / flutter_map |
| 15 | Local cache = **Hive (hive_ce)** | Simple key/value boxes are enough for list caching; fast | Drift (relational, more setup) |
| 16 | Offline-first repositories: emit cache → fetch network → update cache | Instant UI, works offline | Network-only with cache fallback |
| 17 | WebSocket via `web_socket_channel`, **exponential backoff + jitter**, resubscribe + refetch on reconnect | Avoids thundering herd; catches events missed while offline | Polling |
| 18 | Push = **APNs only**, tested with `xcrun simctl push` | iOS-only app, no paid account needed | FCM (better for cross-platform/topics) |
| 19 | Logger wrapper with **redaction** (Authorization, tokens, email) | Brief: no tokens/PII in logs | Raw `logger` |
| 20 | Strict analyzer (`strict-casts/inference/raw-types`) + extra lints | Catches bugs at compile time | Default lints only |
| 21 | Git: **Conventional Commits**, one commit per working step (author commits manually) | Brief grades Git history | Single final commit |
| 22 | Repositories return **`Result<T>`** (`Ok`/`Err`, mirrors Flutter's architecture guide) | Dart has no checked `throws` like Swift — putting the error in the return type makes the compiler force handling | Throw `AppFailure` + `try/catch` in cubit (simpler, but forgetting `try` compiles); fpdart `Either` (extra dep) |
| 23 | `AppFailure` extends **Equatable**; 403 is `ForbiddenFailure`, never a logout | Value equality makes bloc states comparable in `bloc_test`; fixes template bug (403 ≠ 401) | Identity equality |
| 24 | `AppEnv` **validates and fails fast** at launch (missing/invalid URL → `StateError` with a hint) | A misconfigured build crashes immediately with a clear message, not on the first request | Silent defaults |
| 25 | Logger = own wrapper over `debugPrint` with injectable sink; redacts sensitive **keys** (any `*token*`, `*password*`, `authorization`, `email`…) recursively + **patterns** (Bearer, JWT, email) in strings; release = warning+ | Zero deps, every line explainable, unit-testable; Crashlytics would be another sink | `logger` package |
| 26 | Adaptive shell: `NavigationBar` < 700pt, `NavigationRail` ≥ 700pt; tabs via `StatefulShellRoute.indexedStack` | Per-tab navigation stacks preserved (like UITabBarController); rail frees width for iPad list-detail | Single navigator + bottom bar everywhere |
| 27 | Uncaught errors routed through logger via `FlutterError.onError` + `PlatformDispatcher.instance.onError` | Modern replacement for `runZonedGuarded`; one place to add crash reporting | `runZonedGuarded` |
| 28 | **`bootstrap(AppEnv)`** in `lib/bootstrap.dart`; `main.dart` is a one-liner (pattern taken from Howdy) | Startup sequence in one place; adding flavor entry points later = one line each | All startup in `main.dart` |
| 29 | **No native flavors for now**; config (URLs) via env JSON, identity (bundle id/name/icon) would be flavors. Revisit only if time remains after step 13 (ask author) | One backend, no secrets, not scored; ~1–1.5h of Xcode scheme work vs Swift modules (20 pts). `--flavor` + `--dart-define-from-file` combine later with no Dart changes | Howdy-style 3 schemes + `envied` + per-env Dart classes (hard-coded URLs, global `Env()` singleton) |
| 30 | Domain entities = **plain immutable classes + Equatable**; no `copyWith` — state changes are named domain methods (`Booking.applyStatusUpdate`) that enforce the rules | No codegen to explain; value equality lets Cubit skip identical states | Freezed (auto `copyWith`/`==`, but build_runner + generated files) |
| 31 | **JSON parsing lives in the data layer** (hand-written mapper functions, incl. `"IN_PROGRESS"` → `BookingStatus.inProgress`); domain is JSON-free | Domain doesn't know the API's shape; real API with different field names only changes mappers | `fromJson` on entities; json_serializable |
| 32 | Money = **`int priceCents`** in domain; API sends decimal `"price": 45.50` (like a DB `DECIMAL`), mapper converts once with `(price * 100).round()` | Floating-point arithmetic isn't exact (`0.1+0.2`); Dart has no built-in `Decimal`; conversion at the boundary only | `double price` everywhere; API sends `price_cents` (Stripe style) |
| 33 | Refresh = **reactive on 401** in a `QueuedInterceptor`; single-flight by comparing sent vs stored token; refresh + retry via a separate plain Dio; logout only on refresh 400/401 (network errors keep the session) | Correct under concurrency and token rotation; no deadlock; no logout when offline | Proactive refresh by expiry time (Howdy) — misses server-side revocation; refresh per 401 (breaks with rotation) |
| 34 | Interceptor order **[logging, auth]**; logging also on the plain Dio | Dio runs interceptors in list order for all phases, so logging sees the 401 and the refresh/retry | [auth, logging] hides the refresh in logs |
