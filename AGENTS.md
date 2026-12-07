# Repository Instructions

## Project

- Task tracker written end to end in Dart: this shelf backend plus the Flutter client in the sibling `../front_end_flutter_tracker`. The end goal is load testing, so hot-path cost (per-request IO, CPU-bound work, DB round trips) matters as much as correctness.
- An API change is not done until every layer agrees: handler, repository (Mongo and Postgres), validator, model and `*.g.dart`, route in `bin/router/router.dart`, `swagger.yaml`, and on the client `lib/data/rest_client.dart` with its models.

## Structure

- Dart SDK `^3.9.0`; entrypoint `bin/server.dart`. Each isolate binds the port with `shared: true` and owns its DB connection (`ISOLATES`, `0` = one per core). Per-isolate state such as `RoleCache` is not shared between isolates.
- Routes live in `bin/router/router.dart`, handlers in `bin/endpoints`, persistence in `bin/data`, validators in `bin/validators`.
- `DBConnection` picks MongoDB (`DB_TYPE=MONGODB`) or PostgreSQL (anything else). Every repository implements both `interactMongo` and `interactPostgre`. Postgres is incomplete: unimplemented paths throw `UnimplementedError`, which the API returns as 501. The Postgres schema is in `README.md`.

## Configuration

- Configuration goes through `bin/utils/env.dart` (envied); never read `Platform.environment` or `.env` directly. Values are compiled in at build time from `.env`, falling back to the build-time environment, so changing configuration means rerunning `build_runner` and rebuilding.
- `.env` and the generated `bin/utils/env.g.dart` contain secrets and are git-ignored; `.env.example` lists every variable. Add new variables to both `env.dart` and `.env.example`.

## API Rules

- Status codes: 400 bad input, 401 missing or invalid token (and wrong credentials), 403 missing permission, 404 not found, 409 conflict, 501 not implemented for this database. Errors use the `ErrorMessage` body with a matching `statusCode`.
- Handlers do not catch errors: throw the typed exceptions from `bin/utils/error_handler.dart` and let `errorHandlingMiddleware` map them. Responses never include raw exception text or stack traces.
- Read request bodies with `readJson` from `bin/utils/request_body.dart`.
- Identity comes from the JWT (`request.context['userId']`, `['roleId']`), never from the request body. Sign-up must not grant an admin role.
- Permission checks go through `PermissionCheckMixin`; role changes must call `RoleCache.instance.invalidate`.

## Hot Path

- No file, environment or blocking IO in middleware or handlers.
- Run CPU-heavy work (bcrypt) off the request isolate via `PasswordHasher`.
- Avoid per-item queries in list endpoints; prefer one query with `$in` or a join.
- Do not leave `print` debugging in request code; request logging is controlled by `LOG_REQUESTS`.

## Commands

- `dart pub get`
- `dart run build_runner build --delete-conflicting-outputs` after changing `@JsonSerializable` models or `env.dart`. Commit the regenerated `*.g.dart` files except `env.g.dart`.
- `dart analyze` and `dart test` must pass before committing. Tests are unit tests and need no database.
- `dart run bin/server.dart` starts the service; Swagger UI is served at `/docs` from the root `swagger.yaml`.

## Local Stack and Load Testing

- `docker-compose.yml` runs MongoDB (and PostgreSQL with `--profile postgres`, schema in `db/postgres/schema.sql`).
- `tool/seed.dart` seeds MongoDB with roles, an admin, load users, projects and tasks; the test accounts are in `tool/seed_data.dart`. It refuses non-local hosts.
- `tool/load_test.dart` is the Dart load generator. Reports go to the git-ignored `load-results/`. Measure the AOT binary with `LOG_REQUESTS=false`, never `dart run`.
- Project skills in `.claude/skills`: `run-stack`, `load-test`, `add-endpoint`.

## Docker and CI

- The Docker build runs `build_runner`, so `.env` must be in the build context; it stays in the build stage. The container listens on `PORT` (default 8081).
- CI builds with placeholder configuration and checks that generated files are committed, analysis, tests and AOT compilation.

## Commits

- No AI attribution lines in commit messages or PR descriptions. Comments in code only where they explain something non-obvious.
