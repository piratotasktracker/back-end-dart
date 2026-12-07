---
name: add-endpoint
description: Add or change a REST endpoint end to end in the task tracker — backend handler, Mongo and Postgres repositories, validator, model, route, Swagger, tests, and the Flutter client (Retrofit method, model, repository, cubit). Use for any new route, changed request or response shape, or new permission.
---

# Add or change an endpoint

The API contract lives in three places that must agree: backend code, `swagger.yaml`, and the Flutter client in `../front_end_flutter_tracker`. Start by writing down the contract: method, path, permission, request body, response body, error statuses. If any of that is unclear, ask before coding.

Read an existing endpoint of the same kind first and mirror it. `tasks/create_task` is a good POST example, `tasks/get_task` a GET by id.

## Backend (this repository)

1. **Model** in `bin/models/`. Request DTO, DB models (`*DBMongo`, `*DBPostgre`) and the response DTO, all `@JsonSerializable`. Identity fields such as author or owner never come from the body: the handler injects them from `request.context['userId']`.
2. **Validator** in `bin/validators/<area>/` extending `IValidator<T>`. Throw `FormatException` with a field map for invalid input.
3. **Repository** in `bin/data/<area>/` extending `IRepository<DBConnection, T>`:
   - Implement `interactMongo` and `interactPostgre`. If Postgres can't be done now, throw `UnimplementedError()` (returns 501) and say so in your report.
   - Throw `NotFoundException`, `UnauthorizedException`, `UserExistsException` or `FormatException`. Never return raw DB errors.
   - Use the `isBypassed` flag (admin) to decide whether to scope results to the caller.
   - List endpoints: no query per item. Batch lookups with `where.oneFrom` / `$in` or a join; this is the load-test hot path.
   - Role changes must call `RoleCache.instance.invalidate(roleId)`.
4. **Handler** in `bin/endpoints/<area>/` implementing `IHandler` or `IPostHandler`, with `PermissionCheckMixin`:
   - Body via `await readJson(req, Model.fromJson)`.
   - Then `checkPermissions`, validate, call the repository, return `Response.ok`.
   - No try/catch: `errorHandlingMiddleware` maps exceptions.
5. **Permission**: if you add one, add it to `ActionPermission`, the `IRoleModel` fields and `_isGranted` in `bin/utils/permission_check_mixin.dart`, the role models, the seed in `tool/seed.dart`, and the client `lib/util/permission_enum.dart`.
6. **Route** in `bin/router/router.dart`: a path constant in `_AppRoutes`, and `authorizedPipeline` unless the route is deliberately public. Register static segments (`/tasks/me`) before parameterized ones (`/tasks/<id>`).
7. **Swagger**: the path, schemas, `bearerAuth` security, and every status the endpoint can return (400/401/403/404/409/501 as applicable).
8. **Codegen and tests**:
   - Run `dart run build_runner build --delete-conflicting-outputs`.
   - Add unit tests in `test/` for validator rules and any pure logic.
   - Run `dart analyze` and `dart test`.
9. **Load test**: if the endpoint is on a user-facing path, add it to the `mixed` scenario in `tool/load_test.dart`.

## Client (`../front_end_flutter_tracker`)

1. **Model** in `lib/model/` with `@JsonSerializable`, matching the response JSON keys exactly.
2. **Retrofit method** in `lib/data/rest_client.dart` (`@GET`/`@POST`/... with `@Path`, `@Body`, `@Field`).
3. **Repository**: add a method to the interface and implementation under `lib/data/repository/<area>/`, returning `(T?, ErrorMessage?)` like the existing ones. Register any new class in `lib/sl.dart`.
4. **Cubit and states** in `lib/bloc/<area>/`, following the initial/loading/loaded/error pattern. UI in `lib/presentation/` only when asked.
5. **New UI strings** go into every ARB in `lib/localization`, then run `flutter gen-l10n`.
6. Run `dart run build_runner build --delete-conflicting-outputs`, `flutter analyze`, and `flutter test`.

## Finish

- Smoke-test against the running stack (run-stack skill): call the endpoint with a token and check success plus one error case.
- Report what changed in each repository and anything left unimplemented (Postgres, UI).
- Commit each repository separately, with no AI attribution lines.
