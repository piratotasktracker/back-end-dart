---
name: load-test
description: Load-test the task tracker API with the Dart load generator in tool/load_test.dart, report throughput and latency percentiles, and compare against earlier runs. Use when asked to load test, benchmark, measure RPS or latency, or check whether a change made the backend faster or slower.
---

# Load test

The project's goal is measuring a full-Dart stack under load, so results must be reproducible and comparable.

## Prepare

1. Bring the stack up with the run-stack skill: local MongoDB, seeded with at least as many load users as `--users` below.
2. Check `.env` for the server under test: `LOG_REQUESTS=false` (logging dominates at high RPS), `ISOLATES` as intended (`0` = one per core). Regenerate with build_runner after changes.
3. Build and start the AOT server: `dart compile exe bin/server.dart -o build/server && ./build/server` in the background. Never measure `dart run`.
4. Reseed (`dart run tool/seed.dart --reset`) before runs you intend to compare: the mixed scenario creates tasks, and data growth changes latency.

## Run

```bash
dart run tool/load_test.dart --scenario mixed --concurrency 64 --duration 30 --label <what-changed>
```

Scenarios:

- `mixed` — reads plus task creation, the default realistic profile.
- `read` — GET endpoints only; isolates query and serialization cost.
- `login` — only `POST /login`; measures bcrypt throughput.

Options: `--isolates N` for the generator (raise it when the generator itself saturates a core), `--warmup`, `--users`, `--base-url`, `--compare <report.json>`.

The generator shares the machine with the server and database. Keep its isolates low relative to the core count and record the setup in `--label`; numbers from different machines are not comparable.

## Report

Each run writes `load-results/<timestamp>-<scenario>.json` (git-ignored) with config, git SHA and per-operation RPS, p50/p90/p95/p99/max and status counts.

To find regressions, compare against the previous report for the same scenario and settings:

```bash
dart run tool/load_test.dart --scenario mixed --concurrency 64 --duration 30 \
  --compare load-results/<previous>.json --label <what-changed>
```

Tell the user:

- total RPS, p95 and p99, error rate;
- the slowest operations;
- the change against the baseline;
- any non-2xx statuses. 5xx under load usually means DB connection or timeout trouble: check the server output.

Do not call a difference under about 5% a change unless repeated runs agree.

## Finding the bottleneck

- High latency with low server CPU: waiting on the DB (single Postgres connection, N+1 queries in list endpoints such as `GET /tasks/me` and `GET /projects`).
- One core saturated: work is not spread across isolates, or the generator is the limit.
- `login` slow by design: bcrypt cost; compare with `PasswordHasher` running off the request isolate.

Propose fixes with expected impact; re-run with `--compare` after each one.
