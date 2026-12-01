# ServeEasy mock server

Small in-memory Dart (`shelf`) backend implementing the brief's API contract, incl. the
`/ws/bookings` WebSocket. Data resets on restart.

```bash
cd mock_server
fvm dart pub get
fvm dart run bin/server.dart          # http://localhost:8080
```

**Login:** `demo@serveeasy.app` / `password123`

| Env var | Default | Purpose |
|---|---|---|
| `PORT` | 8080 | listen port |
| `ACCESS_TTL_SECONDS` | 900 | access-token lifetime (use 30 to see refresh often) |
| `LATENCY_MS` | 400 | simulated network delay |

## Demo helpers
```bash
# Live status change (pushed over the WebSocket to the app)
curl -X POST localhost:8080/admin/bookings/bkg_2/status \
  -H 'content-type: application/json' -d '{"status":"IN_PROGRESS"}'

# Slow every response down (e.g. to see loading spinners in a demo), no restart
curl -X POST localhost:8080/admin/latency -H 'content-type: application/json' -d '{"ms": 1500}'

# Expire all access tokens now → next app request gets 401 → silent refresh
curl -X POST localhost:8080/admin/expire-tokens

# Force an error on any endpoint
curl -H "authorization: Bearer <token>" "localhost:8080/services?fail=500"
```
New bookings auto-confirm after 8 s (PENDING → CONFIRMED over the WebSocket).

Errors always look like `{"message": "...", "errors": {"field": "..."}}`:
400 validation · 401 missing/expired token · 404 not found / not yours · 409 slot taken or invalid status change · 500 via `?fail=500`.

## Image credits
Service photos (one per category) are hot-linked from Wikimedia Commons:

| Category | Photo | Author | Licence |
|---|---|---|---|
| Cleaning | [Panasonic MCE8013 vacuum cleaner close](https://commons.wikimedia.org/wiki/File:Panasonic_MCE8013_vacuum_cleaner_close.jpg) | see file page | Public domain |
| Plumbing | [Straight Pipe Wrench 3C](https://commons.wikimedia.org/wiki/File:Straight_Pipe_Wrench_3C.jpg) | RIDGID | CC BY-SA 3.0 |
| Electrical | [ELEC Practical Bays Level 2 Wiring](https://commons.wikimedia.org/wiki/File:ELEC_Practical_Bays_Level_2_Wiring_Hands_On_Wolverhampton.jpg) | Charanjitmannu | CC BY-SA 4.0 |
| Beauty | [Nail technician applies a nail design](https://commons.wikimedia.org/wiki/File:Nail_technician_applies_a_nail_design_at_a_manicure_table_during_a_salon_appointment.jpg) | Shixart1985 | CC BY 2.0 |
| Gardening | [Man mowing lawn in a lush garden](https://commons.wikimedia.org/wiki/File:Man_mowing_lawn_in_a_lush_garden.jpg) | Shixart1985 | CC BY 2.0 |
| Moving | [Open Cardboard Moving Box](https://commons.wikimedia.org/wiki/File:Open_Cardboard_Moving_Box_(32067347137).jpg) | HireAHelper | CC BY 2.0 |
