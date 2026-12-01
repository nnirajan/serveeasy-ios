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

# Expire all access tokens now → next app request gets 401 → silent refresh
curl -X POST localhost:8080/admin/expire-tokens

# Force an error on any endpoint
curl -H "authorization: Bearer <token>" "localhost:8080/services?fail=500"
```
New bookings auto-confirm after 8 s (PENDING → CONFIRMED over the WebSocket).

Errors always look like `{"message": "...", "errors": {"field": "..."}}`:
400 validation · 401 missing/expired token · 404 not found / not yours · 409 slot taken or invalid status change · 500 via `?fail=500`.
