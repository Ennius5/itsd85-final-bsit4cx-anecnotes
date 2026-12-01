# Anecnotes Deployment and Operations Manual

Version 1.0 draft (2026-12-01). For the person who runs the Anecnotes server: a school ICT coordinator, or the developer during the demo period. It assumes basic familiarity with Windows, PowerShell and Docker; every command is given in full.

## 1. What runs where

Anecnotes is one Docker Compose stack on one machine. On the demonstration server it runs on a Windows 10 laptop with Docker Desktop (WSL2); a school would run the same `compose.yaml` on an Ubuntu server.

| Container | Image | Job |
|---|---|---|
| `db` | `postgres:17-alpine` | The database (volume `db-data`) |
| `api` | built from `backend/` (PHP 8.2, Laravel 12) | REST API under `/api` |
| `queue` | same image, `queue:work` | AI classification and summaries in the background |
| `web` | built from `frontend/` | The Flutter web app (static files) |
| `proxy` | `caddy:2-alpine` | Serves the web app and passes `/api` to the API; the only published port (`HTTP_PORT`, 8088 on the demo laptop) |
| `quicktunnel` | `cloudflare/cloudflared` | Public HTTPS address `https://*.trycloudflare.com` (changes when the tunnel restarts) |
| `tunnel` (optional) | `cloudflare/cloudflared` | Named tunnel with a fixed domain (needs `CLOUDFLARE_TUNNEL_TOKEN`) |

Outside Docker: the **GitHub Actions self-hosted runner** in `C:\actions-runner` (deploys on every merge), the **secrets file** `C:\anecnotes\prod.env`, and **backups** in `C:\anecnotes\backups`.

Each container is set to `restart: unless-stopped`, so the stack comes back by itself whenever Docker Desktop starts.

## 2. Requirements

- 4 GB RAM or more, 10 GB free disk, a 64-bit CPU (the demo laptop has a 2-core Intel i5-7200U).
- Windows 10/11 with Docker Desktop (WSL2), or Ubuntu 22.04+ with Docker Engine and the Compose plugin.
- Git and the GitHub CLI (`gh`), signed in to the account that owns the repository (only for automatic deployment).
- Internet access for the public address and the hosted AI providers. Without internet the app still works on the local network (section 6).

## 3. First-time installation

1. **Get the code:** `git clone https://github.com/Ennius5/itsd85-final-bsit4cx-anecnotes` and open a PowerShell window in it.
2. **Create the secrets file.** Run `powershell -ExecutionPolicy Bypass -File deploy\setup-runner.ps1`. It creates `C:\anecnotes\prod.env` from `.env.example`, registers the GitHub runner (labels `windows, anecnotes`) and turns on automatic deployment. Then edit `C:\anecnotes\prod.env`:
   - `APP_ENV=production`, `APP_DEBUG=false`, a new random `DB_PASSWORD`;
   - the AI keys and models (section 4);
   - `HTTP_PORT` if port 8080 is taken (on the demo laptop VMware holds 8080, so it is 8088).
3. **Start the stack:** `copy C:\anecnotes\prod.env .env`, then `docker compose --profile quicktunnel up -d --build`. The API runs its migrations on start.
4. **Load the demo accounts** (sample data only): `docker compose exec api php artisan db:seed --force`.
5. **Check it:** open `http://localhost:8088/api/health`; it must say `"status":"ok"` and `"database":"ok"`.
6. **Start the runner** and leave its window open: `C:\actions-runner\run.cmd`.

`.env` (the working copy) and `C:\anecnotes\prod.env` (the master) are separate: the deploy job copies `prod.env` over `.env` on every deployment, so **every settings change goes into `prod.env`**, and into `.env` too if it must apply before the next deployment. Back up `prod.env` before editing it.

## 4. Configuration

All settings are environment variables in `prod.env`; none is in the code. Values are never committed to the repository.

| Group | Variables | Notes |
|---|---|---|
| App | `APP_KEY`, `APP_ENV`, `APP_DEBUG`, `APP_URL`, `FRONTEND_URL`, `HTTP_PORT` | `APP_DEBUG=false` in production |
| Database | `DB_CONNECTION`, `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD` | Host `db` inside Docker |
| AI, main | `AI_ENABLED`, `AI_BASE_URL`, `AI_MODEL`, `AI_API_KEY`, `AI_TIMEOUT_SECONDS`, `AI_MAX_REQUESTS_PER_MINUTE` | Any OpenAI-compatible provider (demo: Groq) |
| AI, fallback | `AI_FALLBACK_BASE_URL`, `AI_FALLBACK_MODEL` (comma-separated list), `AI_FALLBACK_API_KEY`, `AI_FALLBACK_REASONING` | Demo: OpenRouter free models; set `AI_FALLBACK_REASONING=false`, or reasoning models return empty answers |
| Sign-in | `LOGIN_MAX_ATTEMPTS` (default 5), `TOKEN_IDLE_DAYS` (1–30, default 7) | A phone stays signed in offline for `TOKEN_IDLE_DAYS` since it last reached the server |
| Attendance | `ATTENDANCE_EDIT_WINDOW_MINUTES` (15), `ABSENCE_STREAK_DAYS` (3) | Correction window; school days absent in a row that raise a flag |
| Flags | `FLAG_MIN_COUNT`, `FLAG_WINDOW_DAYS` | Count rule: anecdotes of one category within the window |
| Tunnel | `CLOUDFLARE_TUNNEL_TOKEN` | Only for a named tunnel with a fixed domain |

**Privacy (RA 10173).** Free hosted AI providers may keep the text they receive, so the demonstration sends only synthetic data. For real learner records, run an open-weight model on the school's own server (for example Qwen2.5 with Ollama or llama.cpp, which expose an OpenAI-compatible URL) and point `AI_BASE_URL` and `AI_MODEL` at it; no code changes are needed.

## 5. Daily start and stop

**After a restart of the server** double-click **`START ANECNOTES.bat`** on the desktop (it calls `C:\actions-runner\start-anecnotes.bat`). It:

1. starts Docker Desktop if needed and waits for it;
2. starts the GitHub runner in its own window if it is not running (leave that window open);
3. waits until `http://localhost:8088/api/health` answers;
4. prints the public address and copies it to the clipboard. **The address changes after every restart**: give the new one to users.

The same steps are in `C:\actions-runner\START HERE - Anecnotes.txt`.

**Stop everything:** `docker compose stop` (data is kept). **Start again:** `docker compose --profile quicktunnel up -d`.

## 6. Public address and local network

- **Current public address:** double-click `C:\actions-runner\tunnel-url.bat`. It tests the current address and restarts the tunnel only if it is down, then prints and copies the working address. Manually: `docker logs anecnotes-quicktunnel-1 2>&1 | Select-String trycloudflare.com | Select-Object -Last 1`.
- **After the network drops** (the server was moved or Wi-Fi was lost) the tunnel may come back with a new address; run `tunnel-url.bat` and tell users the new one.
- **Phone users** change the address in the app: the pin icon on the bar at the bottom of any screen, paste, **Test**, **Save**. They stay signed in.
- **Fixed address:** with a domain on a free Cloudflare account, create a named tunnel, put its token in `CLOUDFLARE_TUNNEL_TOKEN` and use the `tunnel` profile instead of `quicktunnel`.
- **Without internet** the app still works at `http://<server-ip>:8088` for computers and phones on the same network; AI analysis waits until the internet returns. Release builds of the Android app may refuse plain `http://` addresses (Android's cleartext rule); use the public HTTPS address or a debug build for local-network testing.

## 7. Deploying a new version

Every change goes through a pull request. Two checks must pass before it can be merged: **backend** (Pint, Larastan static analysis, the Pest tests against PostgreSQL) and **frontend** (`flutter analyze`, `flutter test`). Merging to `main` starts the **deploy** job on the self-hosted runner:

```
merge to main ─► backend + frontend checks ─► deploy (self-hosted runner)
                                               ├─ copy C:\anecnotes\prod.env to .env
                                               ├─ docker compose up -d --build   (APP_VERSION = commit)
                                               ├─ php artisan db:seed            (demo accounts, idempotent)
                                               └─ wait until /api/health reports the new commit
```

**Check a deployment:** `gh run list --branch main --limit 1` shows the run; `http://localhost:8088/api/health` must report the new commit. A deployment that does not reach the health check fails and the previous containers keep running.

**If the runner was off:** a deployment waiting more than 24 hours is cancelled by GitHub. Start the runner and re-run it: `gh run rerun <run-id> --failed`.

**Security:** the repository is public, so workflow runs from outside contributors need the owner's approval (Settings → Actions → *Require approval for all external contributors*); otherwise a fork could run code on the server.

## 8. Rolling back

1. On GitHub, open the pull request that caused the problem and click **Revert**; merge the revert. The pipeline redeploys the previous code.
2. If that release changed the database (a migration), either roll back the migration before redeploying (`docker compose exec api php artisan migrate:rollback --step=1`) or restore the backup taken before the release (section 9).
3. Check `/api/health` reports the reverted commit.

## 9. Backup and restore

Backups are plain-SQL `pg_dump` files in `C:\anecnotes\backups` named `anecnotes_YYYY-MM-DD_HHmm.sql`; the newest 14 are kept. They contain personal data: keep them on the server or on encrypted media, never in the repository.

- **Back up now:** `powershell -ExecutionPolicy Bypass -File deploy\backup.ps1`
- **Daily at 6 PM** (run once, as the user who runs Docker):
  ```powershell
  $repo = (Resolve-Path .).Path
  $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$repo\deploy\backup.ps1`""
  Register-ScheduledTask -TaskName 'Anecnotes backup' -Action $action -Trigger (New-ScheduledTaskTrigger -Daily -At 6pm)
  ```
- **Test a backup** without touching live data (restores into a scratch database, compares row counts, drops it):
  `powershell -ExecutionPolicy Bypass -File deploy\restore.ps1 -File C:\anecnotes\backups\<file>.sql -Test`
- **Restore for real** (replaces live data):
  ```powershell
  docker compose stop api queue
  powershell -ExecutionPolicy Bypass -File deploy\restore.ps1 -File C:\anecnotes\backups\<file>.sql -Live
  docker compose start api queue
  ```

On Windows PowerShell 5.1 never redirect a dump with `>` (it writes UTF-16 and corrupts the file); the scripts use `docker cp`.

**Restore test record**

| Date | Backup file | Method | Rows checked | Result |
|---|---|---|---|---|
| 2026-11-30 19:31 | `anecnotes_2026-11-30_1929.sql` (70 KB) | `restore.ps1 -Test` into `anecnotes_restore_test` | All 17 tables, e.g. users 5, sections 3, students 106, enrollments 106, anecdotes 2, ai_analyses 14, audit_logs 36 | Restored counts equal live counts |

## 10. Monitoring

| What | How | Healthy |
|---|---|---|
| App and database | `http://localhost:8088/api/health` | `"status":"ok"`, `"database":"ok"`, the deployed commit |
| Containers | `docker compose ps` | all `running` |
| Logs | `docker compose logs --tail 100 api` (or `queue`, `proxy`, `quicktunnel`) | no repeated errors |
| AI calls | table `ai_analyses` (provider, model, outcome, latency per call) | mostly `ok`; a rise in `fallback_used` or `failed` means a model was retired or rate-limited |
| Sensitive changes | Admin → account menu → **Audit log** | expected actions only |
| Deployments | `gh run list --branch main` | latest run `success` |

**AI health query:**

```powershell
docker compose exec db psql -U anecnotes -d anecnotes -c "select outcome, count(*) from ai_analyses where created_at > now() - interval '1 day' group by outcome"
```

## 11. Routine tasks

| Task | How |
|---|---|
| New school year | Admin: create the sections, assign advisers, then **Import SF1 class list** (web only) for each section and confirm the preview |
| New staff member | Admin → **Manage accounts** → **New account** with a temporary password; the user changes it after signing in |
| Staff member leaves | **Deactivate** the account (signs them out of every device at once) |
| Forgotten password / locked account | **Reset password** / **Unlock** in Manage accounts |
| Anecdotes without an AI category after an outage | `docker exec anecnotes-api-1 php artisan queue:retry all` |
| Flags missed while the AI was down | `docker exec anecnotes-api-1 php artisan flags:scan` |
| A free AI model stopped working | Check the provider's `/models` list, put a working model in `AI_MODEL` or `AI_FALLBACK_MODEL` in `prod.env` (and `.env`), then `docker compose up -d api queue` |
| Re-run the AI evaluation | From `backend/`: `php artisan ai:evaluate` with the AI keys in the environment (see `docs/evaluation/README.md`) |

## 12. The Android app

- **Build** (from `frontend/`): `flutter build apk --release --dart-define=API_BASE_URL=https://<public-address>/api/v1` (debug builds: `--debug`, about 5–13 minutes). The built-in address is only the starting value; users can change it in the app.
- **Install:** share the `.apk` file, or with USB debugging: `adb install -r build\app\outputs\flutter-apk\app-release.apk`.
- **Offline use:** after one online sign-in the app opens offline behind the phone's screen lock for up to `TOKEN_IDLE_DAYS`; new and edited records sync when the phone is online again. Conflicts with newer server data are shown to the user to resolve; the server's newest version wins by default.
- **Phone testing over Wi-Fi or USB:** see `docs/phone-testing.md`.

## 13. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Public address does not open | Tunnel dropped or restarted: run `tunnel-url.bat`; give users the new address |
| `localhost:8088` does not open | Docker Desktop not running: run `START ANECNOTES.bat` |
| Merged, but the site still shows the old commit | Runner window closed: start `C:\actions-runner\run.cmd`; re-run a cancelled deploy with `gh run rerun <id> --failed` |
| "session already exists" when starting the runner | A runner is already running; nothing to do |
| Anecdotes stay "analysis pending" | AI provider down, rate-limited or model retired: check `ai_analyses`, change the model if needed, then `queue:retry all` |
| A phone shows "Offline" while it has internet | The public address changed: update it with the pin icon |
| A phone shows "Connect to continue" | It has not reached the server for more than `TOKEN_IDLE_DAYS`: connect once; nothing was deleted |
| A user cannot sign in | Wrong password (5 tries, then a short wait), or the account is locked or deactivated: Manage accounts |
| Port 8080 already in use | Set `HTTP_PORT=8088` (or another free port) in `prod.env` and `.env` |
| A restored backup is unreadable | It was saved with `>` in PowerShell 5.1 (UTF-16); take dumps only with `deploy\backup.ps1` |

## 14. Known issues

1. **Changing public address.** The free quick tunnel's address changes when it restarts; a fixed address needs a domain (named tunnel).
2. **Free AI providers** have daily limits and may retire models without notice, and they must only receive synthetic data; real use needs a local model.
3. **The demo server is a laptop:** it must be on, with Docker Desktop and the runner started, for the public address and deployments to work.
4. **Offline mode** covers new records, roll calls, anecdote edits and resolutions; SF1 import, SF2 export and admin tasks need a connection, there is no Wi-Fi-only sync setting, and the phone does not pull changes made elsewhere until the user opens them online.
5. **The flag count rule** also counts *positive behavior*; three commendations within 30 days raise a flag.
6. **Offline data after a fresh sign-in.** The phone keeps only what was opened online since signing in; signing out (or switching accounts) clears it. Teachers should open their sections once online after signing in, and phones should not be shared.
