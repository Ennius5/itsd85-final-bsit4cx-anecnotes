# Anecnotes v1.0

Attendance and anecdotal records for a Philippine public high school, with AI-assisted repeated-behavior detection.
Flutter (web and Android) · Laravel 12 API · PostgreSQL 17 · Docker Compose. ITSD 85 final project,
Ethan H. Campomanes, BSIT 4Cx, Central Mindanao University.

## Features

**Attendance**
- Seat plan per section; roll call by tapping seats (present, absent, late, excused), whole day or by period.
- 15-minute correction window by the phone's clock; later changes only by an admin, with a reason; clock-skew warning.
- SF1 class-list import with preview (web); SF2 monthly export in the DepEd layout.
- Per-student attendance history; a flag when a learner is absent 3 school days in a row.

**Anecdotal records and AI**
- Anecdotes written in a few taps, in English, Filipino or Taglish.
- AI category (8 categories) and severity, labeled machine-generated; names redacted before any AI call; main provider
  with fallback; every call logged; a human correction always wins.
- Behavior flags (3 same-category anecdotes in 30 days, any high-severity anecdote, or consecutive absences) for the
  guidance counselor to confirm or dismiss, with an AI summary whose sentences cite their sources.

**Android app offline**
- Encrypted outbox for new anecdotes, roll calls, anecdote edits and resolutions; cached reads; automatic and manual sync.
- Remembered sign-in behind the phone's own screen lock, for `TOKEN_IDLE_DAYS` (1–30, default 7) since the server last answered.
- Sync conflicts shown side by side; the newest server version wins unless the user chooses otherwise; old unsent
  records are reviewed before sending.
- Server address changeable from any screen.

**Administration and reporting**
- Accounts (create, lock, deactivate, reset password), sections, students, audit log.
- Statistics by section and month: pie, bar, line or table; most common categories in the last 30 days.

## Evaluation

| Measure | Target | Result |
|---|---|---|
| Category macro F1 (64 synthetic anecdotes) | ≥ 0.75 | 0.98 |
| Flag precision / recall (10 timelines) | ≥ 0.80 | 1.00 / 1.00 |
| Mean AI latency | — | 1.29 s (p95 2.25 s) |
| SUS (6 users, all roles) | ≥ 68 | 71.3 |
| ISO/IEC 25010 mean | ≥ 3.40 | 4.82 (Excellent) |
| Automated tests | — | 115 backend, 77 client; client coverage 84.6 % |

The AI results come from synthetic data labeled from the model's own category definitions and are likely optimistic;
see `docs/evaluation/README.md` and `docs/evaluation/uat-summary.md` for the limitations.

## Documentation

- System documentation (D1): `docs/01-system-documentation/system-documentation.pdf`
- User manual (D2): `docs/02-user-manual/user-manual.pdf`
- API reference (D3): `docs/03-api/api-reference.pdf` (live: `/api/docs`)
- Research paper (D4, IEEE): `docs/04-paper/anecnotes-ieee.pdf`
- Deployment and operations manual: `docs/05-operations/deployment-operations-manual.pdf`

## Known issues

1. The free Cloudflare quick-tunnel address changes when the tunnel restarts; a fixed address needs a domain.
2. Free AI providers have daily limits, may retire models without notice and must receive only synthetic data; real
   use needs a local open-weight model.
3. Offline mode does not cover SF1 import, SF2 export or admin tasks, has no Wi-Fi-only setting, and keeps only what
   was opened online since signing in.
4. The flag count rule also counts positive behavior.
5. Similar-wording grouping of anecdotes (`pg_trgm`) is not implemented.
6. Release APKs may refuse plain `http://` LAN addresses (Android cleartext policy).

## Upgrading from earlier builds

- `TOKEN_IDLE_DAYS` replaces `SANCTUM_TOKEN_EXPIRATION_MINUTES` (the old variable is ignored).
- New optional settings: `ABSENCE_STREAK_DAYS` (default 3).
- Migrations run automatically when the API container starts.
