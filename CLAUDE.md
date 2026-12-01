# ServeEasy iOS — working agreement

Technical assessment (Swift + Flutter) for Fourteen Zones Technology. Customer booking app for iPhone + iPad
with native Swift modules (Keychain, Core Location, MapKit, push) called via platform channels.
**Deadline Dec 3, 2026 1:00 PM — submit by 12:00 PM.**

Read before working:
- `docs/REQUIREMENTS.md` — condensed brief + scoring + checklist (source of truth for scope)
- `docs/PLAN.md` — step-by-step plan, schedule, progress (update checkboxes as steps finish)
- `docs/DECISIONS.md` — decisions + reasons (append when a new decision is made)

## How we work
- **Go step by step** following `docs/PLAN.md`. One step at a time; at the start of a step explain WHAT and WHY
  (in interview terms), then write the code, then verify (analyze, tests, run on simulator).
- **The author must be able to explain every line** (the brief demands it; there is a live interview).
  Explain non-obvious code, especially Swift: threading, main actor, memory, error mapping.
- **Never `git commit` or `git push`.** The author commits manually. At the end of each step, propose a
  Conventional Commit message (e.g. `feat(auth): add queued refresh-token interceptor`).
- Follow **industry best practice** (official Flutter/Dart/Apple guidance, Bloc library conventions).
  The author's EB Pearls clean-architecture template is a reference, not a rule; fix its known bugs
  (null `err.response!`, double handler call, `>=200 || <300`, 403 treated as 401).
- Scope discipline: prioritise by scoring weight. Don't add features not in REQUIREMENTS.md without asking.

## Layout
```
serveeasy-ios/
├── .fvmrc               # Flutter 3.50.1 (Dart 3.14) — always use `fvm flutter` / `fvm dart`
├── app/                 # Flutter app (package: serveeasy, bundle id: com.nirajan.serveeasy)
│   ├── lib/src/core/    # di, env, network, errors, logging, storage, platform (pigeon), router, theme, widgets
│   ├── lib/src/features/<feature>/{data,domain,presentation}/
│   ├── ios/Runner/      # Swift native modules
│   ├── pigeons/         # Pigeon API definitions
│   └── test/            # mirrors lib/
├── mock_server/         # Dart shelf REST + WebSocket mock
└── docs/
```

## Commands (run from `app/` unless noted)
- Deps: `fvm flutter pub get`
- Codegen: `fvm dart run build_runner build -d`
- Pigeon: `fvm dart run pigeon --input pigeons/<file>.dart`
- Analyze/format/test: `fvm flutter analyze && fvm dart format . && fvm flutter test`
- Run: `fvm flutter run -d "iPhone 17" --dart-define-from-file=env/mock.json` (iPad: `-d "iPad Air 11-inch (M3)"`)
- Mock server (from `mock_server/`): `fvm dart run bin/server.dart`

## Code rules
- Layering: presentation → domain ← data. Domain imports no Flutter/Dio/Hive.
- Errors: data layer throws/maps to sealed `AppFailure`; repositories return `Result<T>`; UI never sees DioException.
- Native → Dart errors are typed codes: `PERMISSION_DENIED`, `PERMISSION_RESTRICTED`, `LOCATION_UNAVAILABLE`,
  `KEYCHAIN_ERROR`, `ITEM_NOT_FOUND`, … Swift replies to Flutter on the main thread.
- Every data screen: loading, empty, error (+retry), offline states.
- Booking rules live in domain (`BookingStatus.canCancel`, allowed transitions) and are unit-tested.
- Logging only through the logger wrapper; never log tokens, passwords, emails, or full response bodies.
- Dispose everything: stream subscriptions, sockets, location updates (cancel stream → Swift stops CLLocationManager).
- Accessibility: `Semantics`/`tooltip` on icon buttons, respect text scaling, contrast in both themes.
- Adaptive: breakpoint ≥ 700 logical px width → list-detail split (iPad).
- No secrets in code. Config through `env/*.json` (`env/*.local.json` is gitignored).

## Environment
macOS, Xcode 26.2, simulators: iPhone 17 / 17 Pro Max / 16e, iPad Air 11"/13" (M3), iPad Pro 13" (M5), iPad mini.
Path contains spaces — if a CocoaPods/Xcode script breaks on it, move repo to `~/Developer/serveeasy-ios`.
