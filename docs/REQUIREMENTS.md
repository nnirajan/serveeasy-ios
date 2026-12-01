# ServeEasy iOS — Assessment requirements (condensed)

Source: "Mobile Developer (Swift + Flutter) – Technical Assessment", Fourteen Zones Technology PL.
**Deadline: Dec 3, 2026, 1:00 PM (target submit 12:00 PM).**
Final note from the brief: *code quality, problem-solving and understanding matter more than feature count. You must be able to explain every line.*

## Scoring (100 + 5 bonus)
| Criterion | Pts |
|---|---|
| Native Swift (Keychain, Core Location, MapKit, push, channels) | 20 |
| Flutter architecture & code quality | 15 |
| State management, offline cache, real-time | 15 |
| UI iPhone + iPad, accessibility | 10 |
| Networking, auth, push, deep links | 10 |
| Business logic (booking rules, status handling) | 10 |
| Testing | 10 |
| Docs, Git history, setup | 10 |

## 3.1 Auth
- [ ] Register + login screens, validation (email format, password >= 8)
- [ ] JWT sent on every protected request via interceptor
- [ ] Token in iOS Keychain via OUR Swift module — never SharedPreferences
- [ ] 401 → logout → login screen (we add refresh-token first; refresh failure → logout)
- [ ] Logout clears Keychain, local cache, in-memory state

## 3.2 Services & nearby
- [ ] Service list: pagination/infinite scroll + pull-to-refresh
- [ ] Search by name; filter by category + price range
- [ ] Detail: description, price, duration, availability, provider location
- [ ] Nearby map screen (native MapKit) + "sort by distance" in list; location from native Swift
- [ ] Inactive services hidden or shown unavailable

## 3.3 Bookings & live updates
- [ ] Create: pick date → available slot → notes → confirm (handle 409 slot taken)
- [ ] My bookings: tabs Upcoming / Completed / Cancelled
- [ ] Booking detail with status timeline
- [ ] Cancel only when PENDING or CONFIRMED, confirm dialog first
- [ ] Statuses PENDING, CONFIRMED, IN_PROGRESS, COMPLETED, CANCELLED — never offer invalid transitions
- [ ] Live status over WebSocket updates list + detail; reconnect with backoff

## 3.4 Offline
- [ ] Cache services + bookings (Hive)
- [ ] Offline: show cached data + offline banner; block server actions
- [ ] Auto refresh when connection returns

## 3.5 Push & deep links
- [ ] Push "booking confirmed" + "status changed": foreground, background, terminated
- [ ] Tap → `serveeasy://bookings/{id}` → booking detail
- [ ] Same link works from Safari and `xcrun simctl openurl`
- [ ] Ask notification permission at a sensible moment (after first booking); handle denial
- [ ] `.apns` payload file in repo + exact `xcrun simctl push` command

## 3.6 Mock API contract
| Method | Endpoint | Purpose |
|---|---|---|
| POST | /auth/register | Create account |
| POST | /auth/login | access_token, expires_in, user (+ refresh_token — our extension) |
| POST | /auth/refresh | Our extension for refresh-token flow |
| GET | /services?page=&size=&q=&category=&lat=&lng= | Paginated, optionally distance-sorted |
| GET | /services/{id} | Detail with provider location |
| GET | /services/{id}/slots?date= | Available slots |
| POST | /bookings | Create booking |
| GET | /bookings/me?status=&page= | My bookings |
| GET | /bookings/{id} | Booking detail |
| POST | /bookings/{id}/cancel | Cancel |
| POST | /devices | Register push token |
| WS | /ws/bookings | `{ booking_id, status, updated_at }` |

Mock must return 400, 401, 404, 409, 500 and simulate a WS status change. App must switch to a real base URL via config.

## 4. Native Swift (ios/Runner or local plugin, typed channels, async/await)
1. [ ] Keychain: save/read/delete JWT, `kSecClassGenericPassword`
2. [ ] Core Location: when-in-use permission, current location (MethodChannel), stream (EventChannel), denied/restricted handled, stop updates when map closes
3. [ ] MapKit as `UiKitView` platform view, pins + tap callback to Flutter
4. [ ] Push: register in AppDelegate; forward device token, received notifications, taps to Dart
5. [ ] Typed errors: `PERMISSION_DENIED`, `LOCATION_UNAVAILABLE`, `KEYCHAIN_ERROR`, …

## 5. Flutter app
- [ ] Screens: splash/session, login, register, service list, nearby map, service detail, booking creation, my bookings, booking detail, profile/logout
- [ ] Layers: presentation / domain / data (repository, API client, WS client, local cache)
- [ ] Loading, empty, error, offline states with retry on EVERY data screen
- [ ] Reusable widgets, consistent theme, light + dark
- [ ] iPhone SE → Pro Max; iPad list-detail split in both orientations
- [ ] Dynamic Type, semantic labels on icon buttons, sufficient contrast
- [ ] Lazy lists, cached + resized images, dispose streams/sockets/location
- [ ] Env config (mock vs real) via `--dart-define`

## 6. Technical
- [ ] Unit tests: repository, state layer (cancel rules), model parsing
- [ ] >= 2 widget tests: login validation, booking list states
- [ ] `flutter analyze` clean, `dart format`
- [ ] Logger wrapper — no tokens / personal data in logs
- [ ] Meaningful incremental Git commits

## 7. Bonus we are doing
- [x] Refresh-token flow with request retry
- [ ] (if time) GitHub Actions CI: analyze + test
- [ ] (if time) XCTest for Keychain module

## 8. Submission
- [ ] GitHub repo
- [ ] README: setup, Flutter + Xcode versions, run on iPhone + iPad simulators
- [ ] `.apns` sample + exact `xcrun simctl push` / `openurl` commands
- [ ] Architecture write-up (half page): folders, state mgmt choice, offline + WS design, channels + platform view design
- [ ] Screenshots / ≤3 min recording: iPhone + iPad, map, live status change, push tap
- [ ] Mock credentials + how to switch mock/real

## 11. Interview topics to prepare
State mgmt at 30+ screens · channel/platform-view errors, threading, main actor · Keychain accessibility + reinstall · background location & battery · APNs vs FCM, NSE, Universal Links vs URL schemes · Instruments leaks/battery, Flutter rebuilds · 409 double booking, WS reconnection · App Store path (certs, profiles, TestFlight, privacy manifest).
