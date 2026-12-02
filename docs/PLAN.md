# Build plan & progress

Deadline Dec 3, 2026 1:00 PM — **submit by 12:00 PM**.
Availability: Dec 1 all day (from 2:30 PM) · Dec 2 from 10:00 AM · Dec 3 10:00 AM–12:00 PM (video + submit only).
Rule: if a step runs >50% over estimate, simplify and move on. Never cut Swift modules, cancel rules, 401/refresh, tests, README.

## Status legend: [ ] todo · [~] in progress · [x] done

### Dec 1
- [x] **0. Scaffold** — folder, fvm 3.50.1, `flutter create` (iOS only, `com.nirajan.serveeasy`), strict analysis_options, VS Code fvm settings, built & launched on iPhone 17 + iPad Air 11" simulators
- [x] **1. Core** (1h) — env config (`env/mock.json`), redacting logger, theme light/dark, go_router shell, get_it injector, `Result` + `AppFailure` — 14 tests; verified on iPhone 17 (light/dark) + iPad Air 11" (nav rail)
- [x] **2. Domain** (1h) — models (User, Service, Provider, Slot, Booking), `BookingStatus` + allowed transitions/`canCancel` (tests → step 13)
- [x] **3. Mock server** (lean) — shelf: auth + refresh rotation, services (search/category/price/distance) + slots, bookings (409, cancel rule), WS `/ws/bookings` + auto-confirm, `/admin/bookings/{id}/status`, `/admin/expire-tokens`, `?fail=`, latency
- [x] **4. Network** (1h) — Dio client, auth + queued refresh interceptor, error → `AppFailure` mapping, logging interceptor
- [x] **5. Swift Keychain** (1.25h) — Pigeon API, save/read/delete, typed errors, reinstall wipe
- [x] **6. Auth flow** (1.75h) — splash/session check, login, register, logout (widget test → step 13)

### Dec 2
- [x] **7. Services** (2.5h) — DONE: state views, connectivity (connectivity_plus + interceptor + /health probe) + offline banner, mappers (cents/Duration), Hive cache in Library/Caches, offline-first repository, ServicesCubit (paging, debounce search, filters, refresh, auto-refresh online, stale-response guard), list page, filter sheet, detail (cubit+page, `extra` handoff, cache fallback). logout (and session expiry) clears every `ClearableCache` (bookings adds its cache in step 8)
- [x] **8. Bookings** (2h) — DONE: repository (REST + Hive cache, `changes` stream that step 9's WS feeds), create flow (date strip → slots → notes → confirm, 409 reloads slots), my bookings tabs (per-tab cubit, paging, cache banner, refresh on changes), detail (timeline, cancel + confirm dialog, 409 reloads), offline blocks create/cancel (widget test → step 13)
- [x] **9. Realtime** (1h) — DONE: `RealtimeSocket` (core, reconnect with full-jitter backoff, ping 20 s, generation guard, token refresh via REST after a failed handshake), repository applies `{booking_id,status,updated_at}` via `applyStatusUpdate` + patches cache (refetch on gap/unknown), `resynced` → list/detail cubits refetch, `RealtimeLifecycle` (open ⇔ signed in && foreground; back online → retry now)
- [x] **10. Swift Location + MapKit** — DONE: Pigeon location (HostApi + `@EventChannelApi` stream, openSettings), Swift `LocationManager` (@MainActor, continuations, stop on cancel), Dart `LocationService` (typed failures); MKMapView platform view (per-view Pigeon channels, weak proxy), brand pins + category SF Symbols + native clustering; Nearby page (permission states, live location, provider card); services "Nearest first" (one fix, `near` rounded 3 dp)
- [x] **11. Swift Push + deep links** — DONE: `serveeasy://` scheme + router host→path mapping (`appPathFromDeepLink`); Pigeon push (HostApi + `@FlutterApi`, since only one event-channel file per Swift module), Swift `PushManager` (UN delegate, foreground banners, APNs token hex, ordered event queue flushed on `listenerReady` → cold-start tap not lost), `aps-environment` entitlement, Dart `PushService` (token → POST /devices while signed in, tap → link via router, permission after a booking + one denial snackbar), `push/*.apns`. Verified on sim: deep link, foreground, background, cold start. README commands → step 13
- [x] **12. Adaptive UI + a11y** — DONE: iPad bookings list-detail split (both orientations, ✕ close, selection cleared on tab change); no CupertinoTabBar and no services split (author's choice); Dynamic Type checked at the largest accessibility size via `simctl ui content_size`: `context.usesLargeText` (≥1.5×) stacks rows on service card, booking card, booking/service detail; tab labels capped at 1.5× (fixed-height bar, like UIKit). Not checked: login, booking form, Nearby
- [ ] **13. Tests + docs** (2.5h — tests deferred here by author's choice) — analyze/format, README, architecture write-up. Owed tests:
  - [x] `BookingStatus` transitions + `canCancel` (step 2)
  - [x] model JSON parsing (step 2)
  - [ ] network: AuthInterceptor (single-flight refresh, logout on rejected refresh, no refresh on /auth/*), mapDioError status table (step 4)
  - [ ] KeychainTokenStore (cache, single JSON item, PlatformException → KeychainException) with a fake KeychainHostApi (step 5)
  - [ ] (bonus) Swift Testing: KeychainStoreImpl save/read/update/delete, KeychainReinstallGuard with a test UserDefaults suite
  - [ ] auth: AuthRepositoryImpl (login/register/restore/logout), SessionCubit (restore, expiry, reasons), LoginCubit/RegisterCubit, Validators, router redirect table (step 6)
  - [ ] services: mappers (cents/Duration), ServicesRepositoryImpl (cache-first, cache fallback), ServicesCubit (debounce, paging, stale guard, refresh), ConnectivityCubit (path + probe) (step 7)
  - [ ] bookings: mappers (status strings, UTC), BookingsRepositoryImpl (cache fallback, `changes` on create/cancel), CreateBookingCubit (stale slots guard, 409), BookingsCubit (`_affects`), BookingDetailCubit (cancel rules, 409) (step 8)
  - [ ] realtime: RealtimeSocket (backoff ceiling, stop during connect, bad JSON) with a fake connector + seeded Random; repository `_onSocketMessage` (apply / stale / gap → refetch) (step 9)
  - [ ] location/nearby: NativeLocationService code mapping (fake host api), NearbyCubit (denied → still loads, reload only after 1 km, cancels watch on close), ServicesCubit sort-by-distance (keeps `near` on search/filter) (step 10)
  - [ ] push/deeplink: `AppRouter.appPathFromDeepLink` table, PushService (token only while signed in + re-sent on login, opened → openLink, askIfNeeded returns null when already decided) (step 11)
  - [x] repository tests with fake API (steps 6–8) — bookings repository (fake Dio adapter + real Hive)
  - [x] cubit tests incl. cancel rules (`bloc_test`)
  - [x] widget: login validation · booking list loading/empty/error/data
- [ ] **14. CI** (0.5h, optional) — GitHub Actions analyze + test

### Dec 3
- [ ] Screenshots + ≤3 min demo video (iPhone + iPad, map, live status, push tap, offline)
- [ ] Final review → submit

## Cut order if behind
price filter UI → sort-by-distance in list → iPad landscape polish → CI → refresh token (fallback: 401 → logout)
Optional if ahead: dev/prod flavors (Xcode schemes + bundle-id suffix) — ask author first
