<p align="center">
  <a href="https://victorfiamon.com.br/en">
    <img src="public/icon-frappe.svg" alt="VF logo" width="112" height="112">
  </a>
</p>

<h1 align="center">My Linktree</h1>

<p align="center">
  Personal landing page and AI-agent-ready resume, live at
  <a href="https://victorfiamon.com.br/en"><strong>victorfiamon.com.br</strong></a>
</p>

<p align="center">
  <a href="https://github.com/Victor-Fiamoncini/my_linktree/actions/workflows/ci.yml"><img src="https://github.com/Victor-Fiamoncini/my_linktree/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/Rails-8.1-CC0000?logo=rubyonrails&logoColor=white" alt="Rails 8.1">
  <img src="https://img.shields.io/badge/Postgres-16%20%2B%20pgvector-4169E1?logo=postgresql&logoColor=white" alt="Postgres 16 + pgvector">
  <img src="https://img.shields.io/badge/MCP-server-CA9EE6" alt="MCP server">
</p>

<p align="center">
  <img src="docs/images/screenshot-desktop.png" alt="Desktop screenshot of victorfiamon.com.br" width="72%">
  &nbsp;
  <img src="docs/images/screenshot-mobile.png" alt="Mobile screenshot of victorfiamon.com.br" width="22%">
</p>

Personal landing page with social links, experience history, a contact form, a RAG-powered
"Do I fit your role?" job matcher, and an MCP server so AI agents can read the resume, assess a job
fit, check availability, and book a meeting directly.

## Highlights

- **MCP server** at `/api/mcp` — five tools (`get_resume`, `list_services`, `check_availability`,
  `schedule_meeting`, `match_job`) any MCP client can call, with a public `/telemetry` feed of
  recent tool calls.
- **RAG job matcher** — paste a job description and get a cited fit summary built from the resume
  and project READMEs, embedded in Postgres with pgvector.
- **Google Calendar bookings** — every meeting booked through the site or `schedule_meeting`
  becomes an event on Victor's calendar with a Google Meet link and an invite to the guest,
  created by a background job so Google's availability never decides whether a booking succeeds.
- **Agent-friendly surface** — `/AGENTS.md` and `/llms.txt` point crawlers and agents at the MCP
  endpoint, with `POST /api/hire` as a plain-HTTP fallback.
- **Pixel-art Catppuccin UI** — Frappé (dark) and Latte themes, English and Brazilian
  Portuguese, built with Hotwire and Tailwind, no JS bundler.

## Tech Stack

- **Ruby on Rails 8** — Hotwire (Turbo + Stimulus) via importmap, no Node/JS build step
- **Postgres 16 + pgvector** — primary database and vector store (via the `neighbor` gem), plus
  Solid Cache (rate limiting), Solid Queue, and Solid Cable
- **Tailwind CSS** — subtle pixel-art styling on a hand-rolled Catppuccin palette: Frappé (dark) by default, Latte via a cookie-backed toggle, via the `tailwindcss-rails` gem
- **`mcp`** — official Ruby MCP SDK, driving the MCP server (`/api/mcp`)
- **OpenAI** (REST: `gpt-6-luna` + `text-embedding-3-small`) — generation and embeddings for the RAG job matcher
  (see [docs/RAG.md](docs/RAG.md))
- **Google Calendar API** (REST, OAuth refresh token) — a Calendar event with a Meet link for each
  booking (see [Google Calendar](#google-calendar))
- **Resend** — transactional email for the contact form and meeting bookings (`:test` delivery in development)
- **Sentry** (`sentry-ruby`/`sentry-rails`) — exception monitoring, DSN pulled from encrypted credentials
- **Better Stack** (`logtail-rails`) — production log drain plus structured events on the API/MCP endpoints, emitted with Rails 8.1's `Rails.event`
- **RSpec** — use case, model, request, mailer and Cuprite system specs, plus a `spec/security/`
  attack suite (prompt injection, XSS, CSRF, SQL/email injection, DoS), with SimpleCov line and
  branch coverage

## Architecture

The codebase keeps business logic independent from Rails proper, mirroring the layered structure
the app had before this migration:

```
app/
├── controllers/
│   ├── api/                   # every JSON endpoint: Public (telemetry, mcp, hire) and Form (contact, job_match)
│   ├── pages_controller.rb    # home page + locale-detecting redirect from the bare /
│   ├── static_controller.rb   # /AGENTS.md, /llms.txt, /sitemap.xml
│   ├── errors_controller.rb   # localized 404 page (config.exceptions_app)
│   └── telemetry_page_controller.rb
├── use_cases/                 # framework-agnostic business logic (constructor-injected deps)
├── events/                    # everything serving Rails.event: the non-production subscriber,
│                              # LogRedaction (redacts contacts before they reach a payload) and
│                              # JobMatchEvents
├── mcp_tools/                 # ApplicationTool base + get_resume, list_services, check_availability,
│                              # schedule_meeting, match_job
├── clients/                   # outbound HTTP: OpenaiEmbedder, OpenaiClient, GithubReadmeClient,
│                              # GoogleCalendarClient, GoogleOauthClient (google:authorize)
├── jobs/                      # CalendarSyncJob (Booking -> Calendar event), PurgeExpiredBookingsJob
├── mailers/                   # ContactMailer, MeetingMailer
├── models/                    # Booking (unique slot_start), AgentConnection, KnowledgeChunk,
│                              # JsonRpcRequest (plain object peeking at an MCP body)
└── javascript/controllers/    # 9 Stimulus controllers (telemetry polling, mobile nav, theme, etc.)

lib/                           # static, request-independent site facts and the text built from
                                # them, autoloaded via config.autoload_lib
├── seo_config.rb              # SeoConfig — plain constants (site URL, MCP endpoint, etc.)
└── agents_content.rb          # renders the two config/agents.yml bodies (AGENTS.md, llms.txt)
```

**Layers:**

- **Use cases** (`app/use_cases/`) hold all business rules as plain Ruby classes with
  constructor-injected collaborators, unit-tested in isolation. Every directory under `app/` is
  its own Zeitwerk root, so these are top-level constants (`ScheduleMeetingUseCase`), not
  namespaced.
- **Models** (`Booking`, `AgentConnection`) replace the old Redis-backed stores; double-booking
  prevention is a DB-level unique index on `slot_start` instead of a Redis `SETNX` reservation key.
- **Controllers** are composition roots — they wire models/services to use cases and translate
  HTTP (or JSON-RPC, for `/api/mcp`) concerns. Rate limiting uses Rails 8's `rate_limit` macro,
  keyed by its default, `request.remote_ip` — the real visitor, because kamal-proxy forwards
  Cloudflare's `X-Forwarded-For` and `config/initializers/trusted_proxies.rb` trusts Cloudflare's
  ranges (see that file's comment). Use cases raise plain `ArgumentError` for
  validation/business-rule failures rather than a deep error hierarchy; controllers and MCP tools
  catch it via `rescue_from`/`rescue` and turn it into a user-facing message. The contact and hire
  use cases both raise the shared `ValidationError` subclass of it, which carries a per-field
  `errors` hash.
- **Agent-facing surface** — `/AGENTS.md` (prose) and `/llms.txt` (a link index in the
  [llmstxt.org](https://llmstxt.org) shape) are two bodies in `config/agents.yml`, both leading
  with the MCP endpoint and its five tools and keeping `POST /api/hire` as the fallback for
  clients that don't speak MCP. Specs assert neither drifts from the tools the server registers
  or links a URL that doesn't route. `robots.txt` disallows `/api/` but explicitly allows
  `/api/mcp`.
- **MCP server** (`Api::McpController`) drives the `mcp` gem's `StreamableHTTPTransport` in
  stateless mode with 5 registered tools. Every tool call is recorded through
  `RecordAgentConnectionUseCase` (in the shared `ApplicationTool` base) before validation runs, so even failed calls show up on
  `/telemetry`. `schedule_meeting` and `match_job` each have their own, stricter rate limit on top of the
  general one.
- **RAG job matcher** — `bin/rails knowledge:ingest`, run by hand, chunks
  `config/profile.yml` and the GitHub READMEs listed in `config/knowledge.yml`, embeds them with
  OpenAI and stores them in pgvector. `MatchJobUseCase` retrieves the closest chunks for a job
  description and has OpenAI's `gpt-6-luna` write a cited summary of how he fits the role. It's served on the homepage
  (`POST /api/job_match`) and as the `match_job` MCP tool. The web endpoint allows 3 requests per 10
  minutes and MCP 5, both capped at 10 per day per IP. Both surfaces share one budget of 100
  calls per day across all visitors and agents; blank or over-long submissions don't count against it. The full walkthrough is in
  [docs/RAG.md](docs/RAG.md).

## Getting Started

```bash
bundle install
docker compose up -d          # local Postgres 16 with pgvector
bin/rails db:create db:migrate
bin/rails knowledge:ingest    # embed the RAG corpus (needs the rag.* credentials below)
bin/dev                       # Rails server + Tailwind watcher
```

No `.env` file needed — database connection and mailer sender/recipient are pulled from Rails'
encrypted credentials at `config/credentials/development.yml.enc`, prefilled to match
`compose.yml` (`my_linktree`/`my_linktree` on `localhost:5435`). To change any of it:

```bash
bin/rails credentials:edit --environment development
```

Development always uses `:test` mail delivery (captured in `ActionMailer::Base.deliveries`,
nothing sent), so there's no Resend API key to configure locally — that only exists in production
credentials (see below).

### First-time key setup

`config/credentials/development.yml.enc` is committed (encrypted, safe for git), but the key that
decrypts it — `config/credentials/development.key` — is gitignored like every `*.key` file, so a
fresh clone can't read it yet. Get it from whoever holds it (e.g. a password manager) and drop it in
`config/credentials/` before running `bin/rails credentials:edit` or booting the app. The one
exception is `config/credentials/test.key`: it's committed, since `test.yml.enc` holds only dummy
values, so the specs run on a fresh clone (and in CI) with no key setup.

If you're setting the app up standalone with no access to the original keys, delete
`config/credentials/development.yml.enc` and regenerate it with real content — none of the
development values are actual secrets, they just need to exist:

```bash
bin/rails credentials:edit --environment development
```

should contain:

| Key                          | Example value (matches `compose.yml`) |
| ----------------------------- | -------------------------------------- |
| `database.host`               | `localhost`                            |
| `database.port`               | `5435`                                 |
| `database.username`           | `my_linktree`                          |
| `database.password`           | `my_linktree`                          |
| `mailer.sender_email`         | `dev@example.com`                      |
| `mailer.recipient_email`      | any address you want test emails addressed to |
| `mailer.resend_api_key`       | placeholder (unused locally — `:test` delivery never calls Resend) |
| `sentry_dsn`                  | placeholder, or a real DSN from your own Sentry project if you want local errors reported |
| `rag.openai_api_key`          | a real OpenAI API key; see [RAG job matcher](#rag-job-matcher-openai) |
| `rag.github_token`            | optional, a GitHub token with public read access; without one, README fetches use GitHub's unauthenticated limit of 60 requests/hour |
| `google.client_id` / `google.client_secret` | optional, a Desktop app OAuth client; see [Google Calendar](#google-calendar) |
| `google.refresh_token`        | optional, printed by `bin/rails google:authorize` |
| `google.calendar_id`          | optional, the calendar bookings go to (a dedicated one, not your main calendar) |
| `google.send_updates`         | `none` locally, so testing never emails a real guest |

Unlike the rest of the table, the `rag.*` keys have to be real to use the feature locally, since
neither API has a test mode. Both have free allowances that easily cover local use. Without them the app still boots and every other page works, but
`bin/rails knowledge:ingest` fails and the "Do I fit your role?" form answers with a generic error.

The `google.*` keys are optional: with any of them missing, `CalendarSyncJob` logs and skips, so
bookings still work and just get no Calendar event.

No `better_stack` key here: the log drain is production-only. Locally the same structured events
are printed to the Rails log instead (lines like `[mcp.request] {...}`), so you can see exactly
what production would ship without sending anything.

`config/credentials/production.yml.enc` has the same shape, but with real production values
(external Postgres connection, real sender/recipient addresses, the `rag.*` keys, a `google.*`
block with its own refresh token and `send_updates: all`, and a real
`mailer.resend_api_key` — this one *is* used, since production delivers mail through Resend). See
[Deployment](#deployment) below.

## Commands

```bash
bin/dev                  # Rails server + Tailwind CSS watcher
bin/rails server          # Rails server only
bundle exec rspec         # Run the test suite (prints line + branch coverage)
bin/rubocop               # Lint (rubocop-rails-omakase)
bin/ci                    # Full CI gate: RuboCop, gem + importmap audits, Brakeman, Tailwind build, specs
bin/rails db:migrate       # Run pending migrations
bin/rails knowledge:ingest # (Re)embed the RAG corpus; only changed chunks are re-embedded
bin/rails google:authorize # Mint a Calendar refresh token, once per environment
```

## Deployment

Deployed with [Kamal](https://kamal-deploy.org) (`config/deploy.yml`) to a single VPS, pulling a
Docker Hub image built from the repo's `Dockerfile`. The image runs as two containers on that host:
`web` (Puma, 2 workers × 5 threads, behind kamal-proxy) and `job` (`bin/jobs`, the Solid Queue
supervisor). `SOLID_QUEUE_IN_PUMA` stays unset — `config/puma.rb` treats any value, even `false`,
as on, which would start a duplicate supervisor per Puma worker.

Each role has a Docker memory cap (`web` 1536m, `job` 768m — ~4x and ~2.2x their measured steady
state), so a bloating process is OOM-killed inside its container rather than starving the host;
Puma respawns a killed worker, and Kamal's `unless-stopped` restart policy covers the container.
If restarts show up without a traffic spike, check `docker inspect <container> --format
'{{.State.OOMKilled}}'` and re-measure with `docker stats` before raising a cap. What led up to it
is in the [container logs](#container-logs), even after the container is replaced.

A non-interactive `kamal app exec` runs in *every* role's container, so pass `--roles=web` for
one-off tasks. Interactive commands (the `console`/`shell`/`dbc` aliases) and `kamal app logs -f`
already target `web`; use `kamal app logs -f --roles=job` for the queue.

Secrets split across two mechanisms, depending on who needs them and when:

- **Rails encrypted credentials** (`config/credentials/production.yml.enc`, decrypted by
  `config/credentials/production.key`) hold everything the *app* needs once it's running:
  production Postgres `host`/`port`/`username`/`password`, mailer `sender_email`/`recipient_email`,
  the Resend `resend_api_key`, `sentry_dsn`, `better_stack.source_token` /
  `better_stack.ingesting_host`, the RAG job matcher's `rag.openai_api_key` /
  `rag.github_token`, and the Calendar sync's `google.*` block. These are per-environment credentials, separate
  from the dev/test keys — a leaked dev/test key can't
  decrypt production secrets. Edit with:

  ```bash
  bin/rails credentials:edit --environment production
  ```

  `config/database.yml`'s production block, the mailer classes, `config/initializers/resend.rb`,
  and `config/initializers/sentry.rb` all read these via `Rails.application.credentials.dig(...)`.
  None of it is a plain env var. `test` has no `sentry_dsn` (`config/credentials/test.yml.enc`
  doesn't define one), so Sentry is a silent no-op there rather than sending events. Better Stack
  behaves the same way: with no `better_stack.source_token` the app keeps its plain STDOUT logger,
  which is also what happens during `assets:precompile` in the Docker build (it runs without the
  credentials key).

- **Kamal secrets** (`.kamal/secrets`) hold what's needed *before* the app can decrypt anything:
  `KAMAL_REGISTRY_PASSWORD` (a Docker Hub access token, exported in your shell before deploying) and
  `RAILS_MASTER_KEY` (read straight from `config/credentials/production.key` on disk — note this is
  the production-scoped key). This is what lets the container decrypt the
  credentials file above at boot — it's the only secret `config/deploy.yml` injects (the `web` role
  also gets the Puma sizing in plain env). `KAMAL_SERVER_IP` is also exported here — not a
  credential, but kept out of `config/deploy.yml` (each role's
  `hosts: - <%= ENV.fetch("KAMAL_SERVER_IP") %>`) since that file is
  committed to a public repo and the origin otherwise isn't discoverable except through Cloudflare's
  proxy — see the origin firewall note under Cloudflare below.

Before the first deploy: export `KAMAL_REGISTRY_PASSWORD` and `KAMAL_SERVER_IP` locally, fill in
the Docker Hub username placeholder in `config/deploy.yml`, and fill in the production credentials
above with real database connection details.

### Container logs

Every container (`web`, `job` and kamal-proxy) logs to the server's journal through Docker's
`journald` driver, set in `config/deploy.yml`. The journal survives deploys and deletes entries
after 30 days. From `web` and `job` it holds the same JSON lines as [Better Stack](#better-stack).
kamal-proxy's log exists only there, and is the only record of edge-to-origin TLS failures (a
Cloudflare 525).

The limits live on the server, so set them up there once, **before** any container logs to the
journal: until then nothing enforces the 30 days the Privacy policy states.

```bash
sudo mkdir -p /etc/systemd/journald.conf.d /var/log/journal
sudo tee /etc/systemd/journald.conf.d/30-retention.conf <<'CONF'
[Journal]
Storage=persistent
MaxRetentionSec=30day
MaxFileSec=1day
SystemMaxUse=2G
CONF
sudo systemd-tmpfiles --create --prefix /var/log/journal
sudo systemctl restart systemd-journald
```

journald only deletes whole files, so daily files keep deletion close to 30 days. At the 2 GB cap
the oldest entries go early. The limits cover the server's whole journal, SSH and system logs
included, so applying them deletes anything there older than 30 days.

- Raising `MaxRetentionSec` breaks the Privacy policy: change its text and version first.
- journald's default rate limit stays. A `Suppressed N messages` line from `docker.service` means a
  burst was dropped.

To check them:

```bash
# prints the four settings above; if one appears twice, the last line wins
systemd-analyze cat-config systemd/journald.conf | grep -E '^(Storage|MaxRetentionSec|MaxFileSec|SystemMaxUse)='
ls /var/log/journal                                  # has a machine-ID directory: the journal is on disk
sudo journalctl --disk-usage
```

To read them, `kamal app logs` and `kamal proxy logs` work as before for running containers. For a
replaced one, ask the journal on the server:

```bash
sudo journalctl -F CONTAINER_NAME                    # every container with entries left
sudo journalctl CONTAINER_NAME=<name> -o cat         # its lines, JSON for the app's own
sudo journalctl CONTAINER_NAME=kamal-proxy --since "2 days ago" -o cat
```

Rollout order, on a server whose containers still use Docker's default log driver:

1. Deploy the Better Stack TLS fix (logtail 0.1.24) alone: it needs nothing on the server.
2. Apply the drop-in above and check it.
3. `kamal deploy` the rest, which moves `web` and `job` to the journal and publishes the matching
   Privacy policy.
4. `kamal proxy reboot`, since `kamal deploy` leaves a running proxy alone. It takes a few seconds
   of downtime; certs live in a volume and survive. **It deletes the proxy's current log**, so save
   anything you need first: `docker logs kamal-proxy > proxy.log 2>&1` on the server.

Then check that every container reports `journald`:

```bash
docker inspect --format '{{.Name}} {{.HostConfig.LogConfig.Type}}' $(docker ps -q)
```

A week later, check `sudo journalctl --disk-usage` against the 2 GB cap. The proxy alone writes about
5 MB a day.

### Better Stack

Production logs are shipped to [Better Stack](https://betterstack.com/logs). To wire up a new
source:

1. In the Better Stack dashboard, go to **Telemetry → Sources → Connect source** and pick platform
   **Ruby**. The source's setup page then shows a **Source Token** and an **Ingesting host**
   (`sNNNNNN.<region>.betterstackdata.com`).
2. Put both in the production credentials:

   ```bash
   bin/rails credentials:edit --environment production
   ```

   ```yaml
   better_stack:
     source_token: <source token>
     ingesting_host: <ingesting host>
   ```

3. `kamal deploy`. No new env var and no change to `config/deploy.yml` or `.kamal/secrets` —
   `RAILS_MASTER_KEY` already decrypts the file.

To verify: **Live tail** on the source should show one `http.request` entry per request, plus the
app's own structured events (`mcp.request`, `api.rate_limited`, `contact.message.sent`, …).
The same JSON lines go to STDOUT, so `kamal app logs -f` keeps working in parallel and the
[container logs](#container-logs) hold them after Better Stack's 3 days.

The connection verifies Better Stack's TLS certificate, the gem's default since logtail 0.1.24.
Never turn that off (`verify_ssl: false` or `INGESTING_VERIFY_SSL=false`): the logs and the source
token would go to anyone able to intercept it.

Logs are shipped in a background thread and dropped rather than queued if the queue fills, so an
unreachable Better Stack slows nothing down and takes nothing offline. Leaving `better_stack` out
of the credentials entirely disables the drain and falls back to plain STDOUT logging.

### RAG job matcher (OpenAI)

The "Do I fit your role?" section and the `match_job` MCP tool call OpenAI for both embeddings
(`text-embedding-3-small`) and generation (`gpt-6-luna`). Every call is billed, but cheaply: a
match costs about $0.0005, and a full re-embed of the corpus a fraction of a cent. Walkthrough and
design notes: [docs/RAG.md](docs/RAG.md).

1. Get the keys:
   - **OpenAI**: at [platform.openai.com](https://platform.openai.com/api-keys), create a project
     key. Add a payment method and set a monthly **budget limit** on the project, so a runaway
     can't bill more than you allow. The app's own 100 calls/day cap already bounds normal use.
   - **GitHub** (optional): a fine-grained token with **Public repositories (read-only)** access
     and no other permissions. It only raises the rate limit for README fetches.
2. Add them to each environment's credentials. `development` and `production` each need their own
   copy, since every environment has its own file:

   ```bash
   bin/rails credentials:edit --environment production
   ```

   ```yaml
   rag:
     openai_api_key: sk-...
     github_token: github_pat_...   # optional
   ```

   Don't add real values to `config/credentials/test.yml.enc`. Its key is committed, and its `rag`
   block holds dummy strings on purpose, since the specs stub every API.
3. Make sure the production Postgres has the **pgvector** extension available. The
   `EnableVector` migration runs `CREATE EXTENSION vector`, and `kamal deploy` fails on
   `db:prepare` if the server doesn't ship it. Locally, `compose.yml` and CI use the
   `pgvector/pgvector:pg16` image, which does.
4. `kamal deploy`, then build the corpus:

   ```bash
   kamal app exec --reuse --roles=web "bin/rails knowledge:ingest"
   ```

   Nothing re-indexes on a schedule. Run the task again whenever `config/profile.yml`, a README
   or the repo list in `config/knowledge.yml` changes. It's idempotent, so only changed chunks
   are re-embedded.

As with Better Stack, no env var or `config/deploy.yml` change is needed: `RAILS_MASTER_KEY`
already decrypts the file. In Better Stack, watch for `job_match.budget_exhausted`: it means the
shared web + MCP cap of 100 calls/day was reached (`surface` says which one hit it). A `job_match.error` with `OpenaiClient::Error` and
`HTTP 429` means OpenAI's rate limit or the project's budget limit was hit.

### Google Calendar

Each **Booking** is mirrored to a Google Calendar event with a Meet link and an invite to the
guest ([ADR 0002](docs/adr/0002-google-calendar-mirrors-bookings.md)). The `Booking` row stays the
source of truth: `ScheduleMeetingUseCase` saves it, then queues `CalendarSyncJob`, which creates the
event through `GoogleCalendarClient`. The event ID is derived from the booking, so a retry never
creates a second event or sends a second invite. Victor's calendar is a consumer Gmail account, where
a service account can't invite guests or create Meet links, so the app acts as Victor through an
OAuth refresh token kept in each environment's credentials:

```yaml
google:
  client_id: ...apps.googleusercontent.com
  client_secret: ...
  refresh_token: ...              # from bin/rails google:authorize
  calendar_id: ...@group.calendar.google.com
  send_updates: all               # `none` in development: never email a real guest
```

The one-time Google Cloud Console setup (OAuth client, consent screen, the dedicated calendar) and
the `google:authorize` walkthrough are in [docs/credentials.md](docs/credentials.md#the-google-block).
Two things are easy to miss:

- **Publish the OAuth app as "In production"** (unverified is fine). In "Testing", Google expires
  refresh tokens after 7 days and every sync starts failing a week later.
- **Production needs its own refresh token.** Run `google:authorize` locally with
  `RAILS_ENV=production` and `config/credentials/production.key` present, save it with
  `bin/rails credentials:edit --environment production`, then `kamal deploy`. As with the other
  services, no env var or `config/deploy.yml` change is needed.

In Better Stack, `booking.calendar_synced` marks a successful sync. `booking.calendar_sync_failed`
means retries ran out or Google refused permanently: the booking exists without an event, so create
it by hand. The job re-raises after emitting it, so the failure also reaches Sentry.

### Cloudflare

`victorfiamon.com.br` is proxied through Cloudflare (Free plan). Two settings matter for this app:

- **SSL/TLS mode** is **Full (strict)**: Cloudflare-to-origin traffic is encrypted *and* the
  origin's certificate is validated. Kamal's proxy holds a real Let's Encrypt cert for both
  hostnames (renewed through Cloudflare), so strict validation passes; plain **Full** would accept
  any cert, self-signed or expired. The flip side: if renewal ever fails, visitors get a **526**
  instead of the site silently carrying on — check the origin cert from the VPS with:

  ```bash
  echo | openssl s_client -connect 127.0.0.1:443 -servername www.victorfiamon.com.br 2>/dev/null \
    | openssl x509 -noout -subject -enddate
  ```

  Never use **Flexible**: it talks plain HTTP to the origin, which `force_ssl` redirects back to
  HTTPS forever. **Minimum TLS Version** (SSL/TLS → Edge Certificates) is **1.2**. HSTS is left
  off in Cloudflare on purpose — Rails' `force_ssl` already sends it.
- **Block AI bots** (Security → AI Crawl Control) is enabled site-wide, which would otherwise 403
  every AI-agent request to `/api/mcp` (Claude, ChatGPT, etc. connector infra) at the edge, before
  it ever reaches Rails. A Custom Rule ("Allow AI agents on MCP endpoint", under Security →
  Security rules → Custom rules) exempts just that path: `http.request.uri.path eq "/api/mcp"` →
  **Skip**, with both **All managed rules** and **All Super Bot Fight Mode Rules** checked — both
  are required, since the AI-bots block runs under Cloudflare's Bot Management ruleset, not the
  general managed-rules category — checking only "All managed rules" looks correct but still
  403s. This rule lives only in the Cloudflare dashboard; there's no Terraform/API config for it
  in this repo.

  Verify it's still active:

  ```bash
  curl -s -o /dev/null -w "%{http_code}\n" -X POST https://www.victorfiamon.com.br/api/mcp \
    -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
    -H 'User-Agent: Claude-User' \
    -d '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}'
  ```

  `200` means it's working; `403` means the exception rule is missing, disabled, or the Skip
  checkboxes regressed to just "All managed rules".

  **Note**: Cloudflare scheduled the standalone "Block AI bots" toggle's deprecation for 2026-09-15, in favor of
  a "mixed-purpose crawlers" preference under AI Crawl Control. The exemption still passed the
  `curl` above (`200`) when re-checked on 2026-11-27.

- **Custom WAF rules** (Security → Security rules → Custom rules) drop obvious junk at the edge
  before it reaches Rails. Two Block rules sit *after* the MCP Skip rule above, so neither touches
  `/api/mcp`:
  1. **Block scanner paths** — `lower(http.request.uri.path)` containing `/.env`, `/.git`,
     `/wp-login`, `/wp-admin`, `/wordpress`, `/xmlrpc.php`, `/phpmyadmin`, `/.aws` or `/.ssh`. None
     of this app's real paths match; these are all vulnerability-scanner probes.
  2. **Block non-standard methods** — `not (http.request.method in {"GET" "POST" "HEAD"
     "OPTIONS"})`. `OPTIONS` is in the allow-list on purpose: the MCP endpoint answers cross-origin
     CORS preflight, so dropping it would break agent clients. The app has no `PUT`/`PATCH`/`DELETE`
     routes, so blocking them (and `TRACE`/`TRACK`/`CONNECT`) costs nothing. Free plan allows 5
     custom rules; these two plus the MCP Skip rule use 3. Like the Skip rule, they live only in the
     dashboard — no Terraform/API config in this repo.

  Verify both fire at the edge (each `403` is Cloudflare's block page, not the origin), while the
  agent surface still passes:

  ```bash
  H=victorfiamon.com.br
  curl -s -o /dev/null -w "%{http_code}\n" https://$H/up                  # 200 — control
  curl -s -o /dev/null -w "%{http_code}\n" -X TRACK https://$H/up         # 403 — method allow-list
  curl -s -o /dev/null -w "%{http_code}\n" https://$H/.env                # 403 — scanner paths
  curl -s -o /dev/null -w "%{http_code}\n" -X OPTIONS https://$H/api/mcp  # 200 — MCP preflight passes
  ```

- **Rate limiting rule** ("Flood protection (all paths)", Security → Security rules → Rate
  limiting rules) throttles floods at the edge before they reach Rails: expression `true` (every
  path, `/api/mcp` included) → block an IP for 10 seconds once it crosses 60 requests/10 seconds.
  Free plan allows only **one** rate limiting rule per zone, so `/api/mcp` can't get its own
  separately-tuned rule without upgrading — it shares this one. That's deliberately safe for
  legitimate AI-agent traffic: the "Allow AI agents on MCP endpoint" Skip rule above does **not**
  check "All rate limiting rules" (so it can't exempt `/api/mcp` from this one even if we wanted
  it to), but 60 req/10s per IP is far more than a normal agent session's handful of tool calls
  would ever hit — only an actual flood trips it. App-level rate limiting (Rails' `rate_limit`
  macro on every `Api::` endpoint, see [Architecture](#architecture) above) still layers on top
  with tighter, tool-aware thresholds (e.g. a stricter limit specifically on `schedule_meeting`
  calls, and a shared daily budget for `match_job`) that this coarse edge rule can't express.
- **Bot Fight Mode** (Security → Settings, under "Bot traffic") is safe to enable here specifically
  *because* the MCP exemption rule already checks "All Super Bot Fight Mode Rules" — confirm that
  checkbox is still checked before turning this on, or it will 403 AI-agent traffic to `/api/mcp`
  the same way "Block AI bots" would.
- **IP Geolocation** (Rules → Settings) must stay **on**, or `CF-IPCountry` never reaches Rails and
  `PagesController#root_redirect` silently falls back to `Accept-Language` — nothing looks broken.
  Safe to trust unconditionally because the origin firewall below restricts inbound 80/443 to
  Cloudflare's ranges, so no outside client can forge it.

  ```bash
  curl -s -o /dev/null -w "%{redirect_url}\n" -H 'Accept-Language: pt-BR' \
    https://www.victorfiamon.com.br/
  ```

  The Portuguese header is the whole point: from a non-Brazilian network expect `.../en`, which
  can only happen if a country header arrived and vetoed it. `.../pt-BR` means no country
  arrived — IP Geolocation is off. Without that header the command returns `.../en` either way
  and proves nothing. From a Brazilian IP or VPN exit, expect `.../pt-BR`.
- **Origin firewall**: none of the above matters if the origin VPS accepts direct connections —
  Cloudflare's proxy, DDoS protection, and every rule above are bypassed by anyone who requests the
  IP directly instead of the domain (Kamal auto-provisions a real Let's Encrypt cert on the VPS
  itself, so the origin answers with a valid 200 to any `Host: victorfiamon.com.br` request, cert
  included — that cert is also logged in public Certificate Transparency logs, independently of
  whether the IP ever leaks elsewhere). The origin's firewall (Hetzner Cloud Firewall, or `ufw` on
  the box) should allow inbound 80/443 **only** from
  [Cloudflare's published IP ranges](https://www.cloudflare.com/ips/), plus SSH from a trusted IP.
  This isn't configured from this repo — set it up in the Hetzner console or over SSH, and keep
  its ranges in sync with `config/initializers/trusted_proxies.rb`. Verify with:

  ```bash
  curl -s -o /dev/null -m 10 -w "%{http_code}\n" \
    --resolve victorfiamon.com.br:443:<VPS_IP> https://victorfiamon.com.br/
  echo "exit=$?"
  ```

  `000` with `exit=28` (timeout) or `exit=7` (refused) means the firewall is working; any HTTP
  status means direct-to-origin access is still open. `--resolve` matters: it sends the hostname as
  SNI, as Cloudflare does. A bare `https://<VPS_IP>/` sends none, kamal-proxy rejects the handshake,
  and curl prints `000` even with the firewall open.

---

Released in 2021.

By [Victor B. Fiamoncini](https://github.com/Victor-Fiamoncini) ☕️
