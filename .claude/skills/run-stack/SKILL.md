---
name: run-stack
description: Start the task tracker locally — database in Docker, seeded data, backend server, optionally the Flutter client — and confirm it answers. Use when asked to run, start or smoke-test the backend or the whole stack, or before a load test or manual API check.
---

# Run the stack

Backend: this repository. Client: `../front_end_flutter_tracker`.

## 1. Database

MongoDB is the default and the only fully implemented backend.

```bash
docker compose up -d mongo
```

PostgreSQL (schema from `db/postgres/schema.sql`, applied on first start only; many endpoints still return 501):

```bash
docker compose --profile postgres up -d postgres
```

If `docker` cannot reach a daemon, tell the user to start Docker Desktop or OrbStack; do not try to install anything.

## 2. Configuration

Configuration is compiled in by envied, so it must be right before building.

- If `.env` is missing, copy `.env.example` and point `DB_URI` at the local database (`mongodb://localhost:27017/task_tracker` or `postgres://tracker:tracker@localhost:5432/task_tracker` with `DB_TYPE=POSTGRES`). Never overwrite an existing `.env` without asking: it may point at the user's real database.
- Confirm `DB_URI` is local before seeding. Read only the host part; do not print secrets.
- After any `.env` change: `dart run build_runner build --delete-conflicting-outputs`.

## 3. Seed (MongoDB)

```bash
dart run tool/seed.dart --reset --users 50
```

Creates Admin and Member roles, `admin@tracker.test`, load users `load-<n>@tracker.test`, projects and tasks. Passwords live in `tool/seed_data.dart`; don't repeat them in chat. The script refuses non-local hosts unless `--allow-remote` is passed; only pass it if the user explicitly asks.

## 4. Server

Development (JIT, quick restart), in the background:

```bash
dart run bin/server.dart
```

For load tests use the AOT binary — JIT numbers are not representative:

```bash
dart compile exe bin/server.dart -o build/server && ./build/server
```

`ISOLATES` and `LOG_REQUESTS` are compile-time; set them in `.env` and regenerate.

## 5. Check

```bash
curl -s localhost:8081/
curl -s -X POST localhost:8081/login -H 'Content-Type: application/json' \
  -d '{"email":"admin@tracker.test","password":"<from tool/seed_data.dart>"}'
```

Then `GET /me` with the token, and open `http://localhost:8081/docs` for Swagger. Report what responded and any non-2xx status with its body.

## 6. Flutter client (optional)

From `../front_end_flutter_tracker`: `flutter pub get`, then `flutter run -d chrome` (or `-d macos`). The API URL is `http://localhost:8081` in `lib/util/constants.dart`. Use the run skill or the browser pane to look at it.

## Stop

Stop the server process you started, then `docker compose down` (add `-v` only if the user wants the data wiped).
