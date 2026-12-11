# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
bin/dev                         # Rails server + Tailwind CSS watcher (foreman via Procfile.dev)
bin/rails server                # Rails server only (no Tailwind watcher — CSS won't rebuild)
bundle exec rspec               # Run all tests
bundle exec rspec spec/requests/api/mcp_spec.rb  # Run one file
bin/rubocop                     # Lint (rubocop-rails-omakase)
bin/rails db:migrate            # Run pending migrations
bin/rails db:create db:migrate  # First-time setup, after `docker compose up -d`
bin/rails knowledge:ingest      # (Re)embed the RAG corpus — needs real `rag.*` credentials
bin/rails google:authorize      # Mint a Calendar refresh token, once per env (docs/credentials.md)
bin/screenshot /en 320x640      # Look at a page at a viewport; auto-shrinks to pass the Read hook
```

Rails 8.1; Ruby version in `.ruby-version`. Postgres 16 with the pgvector extension is required
locally (`docker compose up -d` runs the `pgvector/pgvector:pg16` image, see `compose.yml`). There
is no Redis: rate limiting, jobs, and ActionCable all ride on Rails 8's Postgres-backed Solid Cache
/ Solid Queue / Solid Cable. In production, Kamal runs Solid Queue in its own `job` role
(`bin/jobs`), not inside Puma — never set `SOLID_QUEUE_IN_PUMA`, not even to `false`, and pass
`--roles=web` to non-interactive `kamal app exec` (see [README](README.md#deployment)).

## Validating changes

After any change under `app/`, `lib/`, `config/` or `spec/`, invoke the **`validate`** skill
(`.claude/skills/validate/SKILL.md`) before reporting the work as done — it runs the specs,
RuboCop and Brakeman as a set, and knows this repo's two recurring false alarms (the Postgres
container being down, and leftover rows in the test database). Escalate to `bin/ci` before a
commit; the pre-push hook (`.githooks/pre-push`, via `bin/setup`) runs it again before a push.

`config/ci.rb` is the source of truth for what "green" means. Anything added there belongs in the
skill's fast path too, so the local loop and CI can't drift apart.

Scaffold new Rails components (migrations, models, controllers, helpers, mailers, jobs, Stimulus
controllers) with `bin/rails generate`, then edit the result: generators keep timestamps, naming
and layout consistent. A commit adding one needs a `Generated with: bin/rails generate ...` line in
its body; `bin/check-generator-note` enforces it (commit-msg hook via `bin/setup`, and CI).

## Credentials

All per-environment config lives in Rails' encrypted credentials, one file per environment: no
`.env`, no shared `credentials.yml.enc`. Always pass `--environment` to `bin/rails
credentials:edit`; the bare command edits `development`, and in an environment without a file it
silently creates a new shared pair. Don't set `RAILS_MASTER_KEY` when running specs. Keys per
environment and who reads them: `docs/credentials.md`.

## Architecture

This is a Rails 8 personal landing page using Hotwire (Turbo + Stimulus via importmap — no Node,
no JS bundler). It also serves an MCP server so AI agents can read the resume, check availability,
book a meeting, and get a cited summary of how Victor fits a job description (RAG).

```
app/
  controllers/
    application_controller.rb   # allow_browser, switch_locale, event context
    static_controller.rb        # AGENTS.md, llms.txt, sitemap.xml
    pages_controller.rb, telemetry_page_controller.rb
    privacy_policy_controller.rb  # GET /:locale/privacy — the Privacy policy (ADR 0001)
    api/
      base_controller.rb        # abstract: shared 500/400/429 JSON handlers, template-method hooks
      public_controller.rb      # abstract: any client — no CSRF, English replies, `api.*` events
      form_controller.rb        # abstract: the page's own forms — CSRF kept, localized replies
      contacts_controller.rb    # POST /api/contact — FormController
      job_matches_controller.rb # POST /api/job_match — RAG job-fit summary, FormController
      telemetry_controller.rb   # GET /api/telemetry — last 50 {tool, timestamp}, no auth
      mcp_controller.rb         # POST/GET /api/mcp — see docs/architecture/mcp.md
      hire_controller.rb        # POST /api/hire — the endpoint /AGENTS.md points agents at
  jobs/
    purge_expired_bookings_job.rb  # daily (config/recurring.yml, production): deletes bookings
                                # RETENTION_PERIOD (90 days) past their slot — the one value
                                # the Privacy policy's retention text must read. Emits
                                # `booking.purged`
    calendar_sync_job.rb        # queued by ScheduleMeetingUseCase after saving: creates the
                                # Booking's Calendar event + Meet link (ADR 0002)
  mailers/                      # ContactMailer, MeetingMailer — HTML + text parts, Catppuccin
                                # Frappé layout styled inline via MailerHelper (clients strip <style>)
  models/
    booking.rb                  # unique index on slot_start prevents double-booking
    agent_connection.rb         # MCP tool-call telemetry
    knowledge_chunk.rb          # RAG corpus: text + 1024-dim pgvector embedding (HNSW, cosine)
    json_rpc_request.rb         # plain object: peeks at an MCP body (method, tool, arguments), rewinds it
  clients/                      # outbound HTTP: OpenaiEmbedder, OpenaiClient, GithubReadmeClient,
                                # GoogleCalendarClient, GoogleOauthClient (google:authorize)
  use_cases/                    # framework-agnostic business logic, constructor-injected deps
  events/                       # everything that exists to serve Rails.event (incl. JobMatchEvents)
  mcp_tools/                    # ApplicationTool (abstract) + get_resume, list_services,
                                # check_availability, schedule_meeting, match_job
  helpers/
    privacy_notice_helper.rb    # show_privacy_notice?: the server decides, so it never flashes
                                # (one of several; the rest are ThemeHelper, SeoHelper, ...)
  javascript/controllers/       # Stimulus (privacy_notice_controller.js sets the dismissal cookie)
  views/                        # layouts/, pages/ (home + partials), telemetry_page/,
                                # privacy_policy/, errors/, static/, shared/
lib/                            # static, request-independent site facts and the text built from
                                # them. Autoloaded via `config.autoload_lib` — no `Lib::`
                                # namespace, since these sit directly under lib/.
  seo_config.rb                 # SeoConfig — plain constants (site URL, author, MCP endpoint)
  privacy_policy.rb             # PrivacyPolicy::VERSION (the policy version) and CONTACT_EMAIL
  agents_content.rb             # renders the two config/agents.yml bodies. Response bodies only:
                                # the homepage snippet keeps its own copy, deliberately decoupled
config/
  profile.yml                   # static resume/services data
  availability.yml              # timezone, weekly windows, slot duration, booking horizon
  knowledge.yml                 # GitHub repos whose READMEs join profile.yml in the RAG corpus
  agents.yml                    # two bodies: `content` (/AGENTS.md) and `llms_content` (/llms.txt)
  initializers/
    logtail.rb                  # scopes the logtail-rails railtie (prod: logrageify!, else off)
    event_reporter.rb           # registers the local Rails.event subscriber outside production
    mcp.rb                      # MCP.configure around_request/exception_reporter -> Rails.event
```

### Design notes

Read the matching note before changing its area; each records decisions the code alone doesn't explain.

- `docs/architecture/app-structure.md` — use cases, `ArgumentError`/`ValidationError` handling, Zeitwerk namespacing.
- `docs/architecture/api.md` — any `Api::` endpoint: picking `PublicController` vs `FormController`, `render_error`, rate limits (declaration order is load-bearing).
- `docs/architecture/mcp.md` — `Api::McpController`, the transport, `ApplicationTool` and why tools skip `required:`.
- `docs/architecture/pages.md` — locale routing and the bare-`/` redirect, the Privacy policy and its policy version, the Privacy notice, the 404 page.
- `docs/architecture/agent-surface.md` — `/AGENTS.md`, `/llms.txt`, `config/agents.yml` (a literal `%` raises).
- `docs/architecture/rag.md` — the job-fit matcher, its corpus and `knowledge:ingest`.
- `docs/architecture/ui.md` — styling: `px-*` borders, fonts, theme cookie, favicon, breakpoints, Windows and Dialog boxes; any JS that removes or changes an element (Turbo page cache).
- `docs/architecture/operations.md` — Cloudflare WAF, Sentry, Better Stack, container logs (journald), and every `Rails.event` name.

## Testing

RSpec, mirroring `app/` and `lib/` under `spec/`; every production file has a spec. Controllers are
covered by `spec/requests/*`, and there are **no view specs**: a template is covered by the layer
that renders it. Hostile input goes in `spec/security/`, so add a case there when adding an
endpoint or a new place input is echoed. Use `travel_to` for anything touching
`CheckAvailabilityUseCase`, `GetXpYearsUseCase` or `PurgeExpiredBookingsJob`. Which spec pins
which template, the coverage floor and the attack suite: `docs/testing.md`.

## Code Style

Rubocop with `rubocop-rails-omakase` (Rails' default Omakase style — no custom `.rubocop.yml`
rules beyond what the generator added). Run `bin/rubocop -a` to auto-correct (safe cops only).

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `Victor-Fiamoncini/my_linktree` (via `gh`). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
