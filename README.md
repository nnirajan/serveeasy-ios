# ServeEasy

A customer booking app for **iPhone and iPad**: browse local services, see
providers on a map, book a time slot, and follow the booking's status live.

The UI and business logic are **Flutter**. The platform features the brief
asks for are **native Swift modules**, called from Dart through type-safe
**Pigeon** platform channels:

| Native module | What it does |
|---|---|
| **Keychain** | Stores the auth tokens (`AfterFirstUnlockThisDeviceOnly`), wipes them on the first launch after a reinstall |
| **Core Location** | Permission states, one-shot position, live updates as a stream (stopped when the screen closes) |
| **MapKit** | Native `MKMapView` as a Flutter platform view: provider pins, category icons, clustering, pin taps sent back to Flutter |
| **Push (APNs)** | Permission, device token → backend, banners in the foreground, tap handling from foreground, background and cold start |

A small local **Dart mock server** (REST + WebSocket) is included, so the
real network stack runs end to end: token refresh on 401, 409 conflicts,
live status updates and reconnects.

---

## Contents

- [Requirements](#requirements)
- [Setup](#setup)
- [Run](#run)
- [Try the native features](#try-the-native-features)
- [Mock server](#mock-server)
- [Tests](#tests)
- [Architecture](#architecture)
- [Project structure](#project-structure)
- [Known limitations](#known-limitations)

---

## Requirements

| Tool | Version |
|---|---|
| macOS | Apple silicon recommended (simulator push tokens) |
| Xcode | 26.2 |
| Flutter | **3.50.1** (Dart 3.14), pinned in `.fvmrc` |
| [FVM](https://fvm.app) | to use the pinned Flutter version |
| iOS deployment target | 15.0 |

All commands below use `fvm flutter` / `fvm dart`. Without FVM, use a global
Flutter 3.50.1 and drop the `fvm` prefix.

---

## Setup

```bash
git clone <this repo> serveeasy-ios
cd serveeasy-ios
fvm install                      # installs Flutter 3.50.1 from .fvmrc

cd mock_server && fvm dart pub get && cd ..
cd app && fvm flutter pub get && cd ..
```

CocoaPods/SPM run automatically on the first iOS build.

---

## Run

**1. Start the mock server** (keep it running in its own terminal):

```bash
cd mock_server
fvm dart run bin/server.dart
# ServeEasy mock server on http://localhost:8080
```

**2. Run the app** (from `app/`):

```bash
# iPhone
fvm flutter run -d "iPhone 17" --dart-define-from-file=env/mock.json

# iPad (list-detail split, navigation rail)
fvm flutter run -d "iPad Air 11-inch (M3)" --dart-define-from-file=env/mock.json
```

**3. Log in** with the demo account:

| Email | Password |
|---|---|
| `demo@serveeasy.app` | `password123` |

Or register a new account (stored in memory until the server restarts).

> The mock providers are in Sydney. Give the simulator a location there:
> `xcrun simctl location booted set -33.8688,151.2093`

### Configuration: mock vs real backend

Configuration is passed at build time with `--dart-define-from-file`
(no secrets in code):

| File | Purpose |
|---|---|
| `app/env/mock.json` | Local mock server (`http://localhost:8080`, `ws://…/ws/bookings`) |
| `app/env/prod.example.json` | Template for a real backend (`https://…`, `wss://…`) |
| `app/env/*.local.json` | Your own copies; **git-ignored** |

To point at a real backend, copy `prod.example.json` to `prod.local.json`,
set the URLs, and run with `--dart-define-from-file=env/prod.local.json`.
The app validates the URLs at launch and stops with a clear message if one is
missing or invalid.

**Real device on the same Wi-Fi:** the server listens on all interfaces, so
use your Mac's IP (e.g. `http://192.168.1.20:8080`) in a local env file.

---

## Try the native features

Run these from the **repository root** while the app is running. `booted`
targets the running simulator (or use its UDID from `xcrun simctl list`).

### Push notifications

Push permission is requested **after your first booking**. Book a slot, tap
**Allow**, then:

```bash
# "Booking confirmed" → tap opens serveeasy://bookings/bkg_1
xcrun simctl push booted push/booking_confirmed.apns

# "Your provider is on the way" → tap opens serveeasy://bookings/bkg_2
xcrun simctl push booted push/status_changed.apns
```

Try it in all three states:
- **Foreground**: the banner still shows (the app opts in via `willPresent`).
- **Background**: press Home (⇧⌘H), send, tap the banner.
- **Terminated**: swipe the app away in the app switcher, send, tap the
  banner. The app launches and opens the booking.

The payload format (`push/booking_confirmed.apns`):

```json
{
  "Simulator Target Bundle": "com.nirajan.serveeasy",
  "aps": {
    "alert": { "title": "Booking confirmed", "body": "Deep house clean with Sparkle Cleaning Co is confirmed." },
    "sound": "default"
  },
  "link": "serveeasy://bookings/bkg_1"
}
```

### Deep links

```bash
xcrun simctl openurl booted "serveeasy://bookings/bkg_1"            # booking detail
xcrun simctl openurl booted "serveeasy://bookings?tab=cancelled"    # a bookings tab
xcrun simctl openurl booted "serveeasy://services/svc_1"            # service detail
```

The same links work from Safari on the simulator (type the URL in the address
bar; iOS asks "Open in 'Serveeasy'?"). Signed out? You log in first, then
land on the linked page.

### Live booking status (WebSocket)

Open a booking, then change its status on the server:

```bash
curl -X POST localhost:8080/admin/bookings/bkg_1/status \
  -H 'content-type: application/json' -d '{"status":"CONFIRMED"}'
```

The detail screen and the list update immediately. New bookings are also
confirmed automatically about 8 seconds after creation.

### Location and map

Open **Nearby**: the app asks for location access, shows providers as
clustered pins with category icons, and follows you while the screen is open.
Deny the permission to see the explanation and **Open Settings** action. In
the **Services** list, **Nearest first** sorts by distance.

### Dynamic Type

```bash
xcrun simctl ui booted content_size accessibility-extra-extra-extra-large
xcrun simctl ui booted content_size large      # back to default
```

---

## Mock server

`mock_server/` is a small [shelf](https://pub.dev/packages/shelf) app with
in-memory data (6 providers, 30 services, bookings). Restarting it resets all
data and sessions; the app then shows **Session expired** and asks you to log
in again.

| Endpoint | Purpose |
|---|---|
| `POST /auth/register`, `/auth/login`, `/auth/refresh`, `/auth/logout` | Auth with refresh-token rotation (access token lives 15 min) |
| `GET /services?page&size&q&category&min_price&max_price&lat&lng` | Paginated, searchable, filterable, distance-sorted with `lat`/`lng` |
| `GET /services/{id}`, `GET /services/{id}/slots?date=YYYY-MM-DD` | Detail and slots |
| `POST /bookings` | Create (`409` if the slot was taken) |
| `GET /bookings/me?status=upcoming\|completed\|cancelled` | My bookings by tab |
| `GET /bookings/{id}`, `POST /bookings/{id}/cancel` | Detail, cancel (`409` if no longer cancellable) |
| `POST /devices` | Register an APNs device token |
| `WS /ws/bookings` | Live `{booking_id, status, updated_at}` messages |

Testing helpers:

| Helper | Effect |
|---|---|
| `POST /admin/bookings/{id}/status` `{"status": "…"}` | Change a booking's status (pushed over the WebSocket) |
| `POST /admin/expire-tokens` | Expire all access tokens → the next request refreshes |
| `POST /admin/latency` `{"ms": 1500}` | Change the simulated network delay (default 400 ms) |
| `?fail=500` on any request | Force an error response |
| `PORT`, `LATENCY_MS` env vars | Server port and delay at start-up |

---

## Tests

```bash
cd app
fvm flutter analyze
fvm flutter test          # 82 tests
```

| Area | What is covered |
|---|---|
| Domain rules | Every booking status transition, `canCancel`, applying live updates (stale/impossible updates ignored) |
| Model parsing | JSON → entities: decimal price to integer cents, UTC times, status strings, malformed input |
| Repository | `BookingsRepositoryImpl` with a fake Dio adapter and a real Hive cache: offline fallback, 404 not hidden by the cache, cancel announced only on success, malformed responses never cached |
| Cubit | `BookingDetailCubit` cancel rules with `bloc_test`: success, 409 → reason + reload, offline, not cancellable, double tap |
| Widgets | Login validation; bookings list loading / empty / error + Retry / data; adaptive shell (bottom bar vs rail) |
| Core | Env validation, `Result`, log redaction |

---

## Architecture

**Layers.** Each feature (`auth`, `services`, `bookings`, `nearby`,
`profile`) has three folders: `data` (API, cache, JSON mappers, repository
implementation) → `domain` (entities, rules, repository interfaces) ←
`presentation` (Cubits and widgets). The domain imports no Flutter, Dio or
Hive. Repositories return `Result<T>` with a sealed `AppFailure`, so the UI
never sees a `DioException` or `PlatformException`. Shared infrastructure
lives in `core/` (DI, router, network, realtime, location, push, storage,
widgets) and never imports a feature.

**State management.** One `Cubit` per screen (flutter_bloc), each with a
single immutable, `Equatable` state that combines a `LoadStatus` with the
data. A screen can therefore show cached data, a refresh indicator and an
error at the same time. Screens don't talk to each other: shared changes flow
through repository streams. For example, cancelling on the detail screen
emits on `BookingsRepository.changes`, and only the affected list tabs
refresh. App-wide state is limited to `SessionCubit` and `ConnectivityCubit`.
Navigation is URL-based (go_router), with the router's `redirect` acting as
the auth coordinator, so every screen is deep-linkable. Dependencies are
wired once in `core/di/injector.dart` and passed through constructors, which
keeps every class testable with fakes.

**Networking and offline.** Dio with three interceptors: connectivity,
redacted logging, and auth. The auth interceptor is a `QueuedInterceptor`:
on a 401 it refreshes the token **once** for any number of concurrent
requests, retries through a separate client (to avoid a deadlock), and only
signs the user out if the refresh token is rejected (never just because the
device is offline). Lists are **offline-first**: the cached page (Hive, in
`Library/Caches`) shows instantly, then the network result replaces it and is
saved. Every data screen has loading, empty, error-with-retry and offline
states. Create and cancel are never faked: they wait for the server, and a
409 shows the reason and reloads.

**Realtime.** `RealtimeSocket` keeps a WebSocket open only while the user is
signed in and the app is in the foreground (in the background, push takes
over). It reconnects with exponential backoff and full jitter (1 s → 30 s),
pings every 20 s, refreshes the token if the handshake returns 401, and after
every reconnect screens **refetch**, because events sent while disconnected
are lost (connect first, then refetch, so nothing falls into the gap). The
repository applies each update through the domain rule
(`Booking.applyStatusUpdate`), which ignores stale or impossible transitions.

**Native channels and the platform view.** Every channel is defined once in
`app/pigeons/*.dart` and generated for both sides by Pigeon, so Dart and
Swift are type-checked against each other. Swift replies on the main thread;
blocking Keychain work runs in a Swift `actor`; Core Location, MapKit and
UIKit run on the main actor. Errors cross the bridge as stable codes
(`KEYCHAIN_ERROR`, `PERMISSION_DENIED`, `PERMISSION_RESTRICTED`,
`LOCATION_UNAVAILABLE`) and are mapped to `AppFailure`s in Dart. The location
stream is an event channel: cancelling the Dart subscription stops
`CLLocationManager`. The map is a `UiKitView` backed by a
`FlutterPlatformViewFactory`; each map instance gets its own Pigeon channels
(suffixed with the platform view id), registers a **weak proxy** so the
channel never keeps a closed map alive, and unregisters in `deinit`. Push
events that happen before Dart is running (the device token, or a tap that
launched the app) are queued in Swift and delivered in order once Dart calls
`listenerReady()`.

**Adaptive UI and accessibility.** At 700 pt and wider (every iPad, both
orientations) the bottom bar becomes a navigation rail, and My bookings shows
the list and the detail side by side. At accessibility text sizes (≥ 1.5×),
rows stack vertically instead of squeezing text. Icon buttons have tooltips
(read by VoiceOver), and colours come from Material 3's generated light and
dark schemes.

Each decision, with its reason and the alternative considered, is recorded in
[`docs/DECISIONS.md`](docs/DECISIONS.md).

---

## Project structure

```text
serveeasy-ios/
├── .fvmrc                       Flutter 3.50.1
├── app/                         Flutter app (com.nirajan.serveeasy)
│   ├── env/                     mock.json, prod.example.json
│   ├── lib/
│   │   ├── main.dart            → bootstrap.dart (startup sequence)
│   │   └── src/
│   │       ├── app.dart
│   │       ├── core/            di, router, network, realtime, location,
│   │       │                    push, storage, errors, logging, theme, widgets,
│   │       │                    platform/pigeon (generated Dart)
│   │       └── features/
│   │           ├── auth/        data · domain · presentation
│   │           ├── services/
│   │           ├── bookings/
│   │           ├── nearby/
│   │           └── profile/
│   ├── ios/Runner/              Swift: Keychain/ Location/ Map/ Push/ Shared/
│   │                            Pigeon/ (generated Swift), AppDelegate.swift
│   ├── pigeons/                 Pigeon channel definitions
│   └── test/                    mirrors lib/
├── mock_server/                 Dart shelf: REST + WebSocket
├── push/                        sample .apns payloads
└── docs/                        REQUIREMENTS · PLAN · DECISIONS
```

Regenerate a channel after editing its definition (from `app/`):

```bash
fvm dart run pigeon --input pigeons/location_api.dart
```

New Swift files must be added to the Runner target in Xcode (the project
does not pick them up automatically).

---

## Known limitations

- The iPad list-detail split is implemented for **My bookings**; the services
  list stays full-screen on iPad.
- Deep links use the custom `serveeasy://` scheme (as the brief asks). In
  production I would use Universal Links (verified domain, no "Open in…?"
  prompt, web fallback).
- No in-app account deletion yet (required by App Store guideline 5.1.1(v)
  for apps with sign-up).
- Location is When In Use only; no background tracking.
- No Notification Service Extension (rich or encrypted notifications).
- No build flavors; configuration is per environment file.
- No CI pipeline yet.

---

Git history follows [Conventional Commits](https://www.conventionalcommits.org),
one commit per working step.
