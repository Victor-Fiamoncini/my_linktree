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
commit or push.

`config/ci.rb` is the source of truth for what "green" means. Anything added there belongs in the
skill's fast path too, so the local loop and CI can't drift apart.

Always scaffold new Rails components (migrations, models, controllers, mailers, jobs, etc.) with
the Rails CLI generators (`bin/rails generate migration ...`, `bin/rails generate model ...`)
rather than hand-writing the file — they keep migration timestamps, naming conventions and file
layout consistent. Edit the generated file afterward for the specifics this app needs.

## Credentials

There is no `.env`/`dotenv-rails` — all per-environment config lives in Rails' encrypted
credentials, not env vars. Edit with `bin/rails credentials:edit --environment <env>`.

- `config/credentials/development.yml.enc` (key: `config/credentials/development.key`) —
  `database.*` (matching `compose.yml`), `mailer.sender_email`/`recipient_email`, `sentry_dsn`,
  `rag.openai_api_key` and optional `rag.github_token`. No `better_stack`: the
  log drain is production-only.
- `config/credentials/production.yml.enc` (key: `config/credentials/production.key`) — same shape,
  plus `mailer.resend_api_key` and `better_stack.source_token`/`ingesting_host`.
- `config/credentials/test.yml.enc` (key: `config/credentials/test.key`, **committed**) — only a
  dummy `mailer` block (test needs non-nil values so `mail()` doesn't raise), a dummy `rag` block,
  and deliberately no `sentry_dsn`, so `Sentry.init` no-ops. The key is committed so CI needs no
  secret; never put a real value here. `config.require_master_key = true` in `test.rb` makes a missing key fail at boot
  rather than silently yield empty credentials. Don't set `RAILS_MASTER_KEY` when running specs:
  the env var wins over `test.key` and fails to decrypt.
There is no shared `config/credentials.yml.enc`/`config/master.key`: every environment has its own
file. **Gotcha**: the bare `bin/rails credentials:edit` edits the current `Rails.env`'s file
(default: `development`), and in an environment without one it silently creates a new shared pair.
Always pass `--environment`.

`config/database.yml`, the three mailers, and the `resend`/`sentry` initializers read these via
`Rails.application.credentials.dig(...)`. `test` keeps the ENV-based `default` anchor, whose
fallbacks already equal `compose.yml`'s, so its database config needs no credentials or env var.
Deploy-side secrets (`RAILS_MASTER_KEY`, `KAMAL_*`) are in [README](README.md#deployment).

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
      mcp_controller.rb         # POST/GET /api/mcp — see "MCP server" below
      hire_controller.rb        # POST /api/hire — the endpoint /AGENTS.md points agents at
  mailers/                      # ContactMailer, MeetingMailer — HTML + text parts, Catppuccin
                                # Frappé layout styled inline via MailerHelper (clients strip <style>)
  models/
    booking.rb                  # unique index on slot_start prevents double-booking
    agent_connection.rb         # MCP tool-call telemetry
    knowledge_chunk.rb          # RAG corpus: text + 1024-dim pgvector embedding (HNSW, cosine)
    json_rpc_request.rb         # plain object: peeks at an MCP body (method, tool, arguments), rewinds it
  clients/                      # outbound HTTP: OpenaiEmbedder, OpenaiClient, GithubReadmeClient
  use_cases/                    # framework-agnostic business logic, constructor-injected deps
  events/                       # everything that exists to serve Rails.event (incl. JobMatchEvents)
  mcp_tools/                    # ApplicationTool (abstract) + get_resume, list_services,
                                # check_availability, schedule_meeting, match_job
  javascript/controllers/       # Stimulus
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

### Key design decisions

- **Use cases** (`app/use_cases/`) contain all business logic and have no controller/view
  dependency. They're unit-tested in isolation with doubles/instance_doubles for collaborators.
  `GetProfileUseCase` and `ListServicesUseCase` load `config/profile.yml` directly via
  `Rails.application.config_for(:profile)` — there's no `ConfigDatabase` wrapper class.
- **Errors**: no error hierarchy to speak of — use cases raise plain `ArgumentError` (messages like
  `"Missing required fields"` or `"Slot unavailable"`) for validation/business-rule failures. The
  one exception is `ValidationError` (`app/use_cases/validation_error.rb`), which subclasses it and
  carries a per-field `errors` hash so the contact and hire forms can highlight the offending
  inputs. Controllers catch it via `rescue_from ArgumentError`, MCP tools via `ApplicationTool.call`; `Api::FormController` adds a `rescue_from ActionController::InvalidAuthenticityToken` so
  an expired session gets a localized JSON 422, and anything else falls through
  to a generic `rescue_from StandardError`. A malformed JSON body is a 400, not a 500:
  `rescue_from StandardError` would otherwise catch the `ParseError` and report an error-level event,
  so `Api::BaseController` rescues it *after* its `StandardError` handler, and `request_locale`
  falls back to the default locale instead of re-raising.
- **Api controller hierarchy**: every JSON endpoint lives under `Api::` and `/api`, and inherits
  one of two abstract classes, picked by *who calls it*. `Api::BaseController` owns the shared
  500/400/429 handlers and asks subclasses for `event_namespace`, `internal_server_error_body` and
  `too_many_requests_body` (it raises `NotImplementedError` otherwise). Every error response —
  shared or per-controller, `rescue_from` block or `rate_limit … with:` lambda — goes through its
  `render_error(status, event, body, **payload)`, which emits the event then renders the JSON. It
  also turns off `wrap_parameters`: endpoints read top-level keys, so the controller-named copy
  only logged as unpermitted. `Api::PublicController` (hire, mcp, telemetry) is for arbitrary clients: it skips CSRF, replies in English and emits
  `api.*` events tagged with controller/action. `Api::FormController` (contacts, job_matches) is
  for the page's own Stimulus forms: CSRF stays on (`spec/security/csrf_spec.rb` guards it),
  replies come from `t("<controller_name>.*", locale: request_locale)` via `localized`, and events
  use the subclass's own namespace (`contact.*`, `job_match.*`). A new endpoint picks its parent
  by that question; never make a browser-form endpoint a `PublicController`, since that silently
  drops CSRF.
- **Rate limiting**: Rails 8's declarative `rate_limit` macro on every `Api::` endpoint
  (`Api::ContactsController`, `Api::HireController`, `Api::JobMatchesController`,
  `Api::McpController`, `Api::TelemetryController`), backed by `Rails.cache` (Solid Cache in dev/production, `MemoryStore` in
  test). Limits key on the macro's default, `request.remote_ip`: kamal-proxy runs with
  `forward_headers: true` and `config/initializers/trusted_proxies.rb` trusts Cloudflare's ranges,
  so it resolves to the real visitor, and forged `X-Forwarded-For` values from a non-Cloudflare
  hop are ignored. Don't key on `CF-Connecting-IP` — it's only unforgeable while the origin
  firewall holds. Specs vary the client with `REMOTE_ADDR`. `Api::McpController` declares two named limiters
  on the same action — a general one and a `schedule_meeting`-specific one whose `if:` proc
  reads the JSON-RPC body through `JsonRpcRequest` (which rewinds it for the transport) so it only counts calls by that name (`match_job` has its
  own too). The controllers catch `ActionController::TooManyRequests` via `rescue_from` rather
  than the macro's `with:`. The exceptions are the two global limiters below. Each job match
  is billed by OpenAI, so both surfaces stack per-IP limits (web: 3/10 min and
  10/day; MCP `match_job`: 5/10 min and 10/day) and then one shared cap of
  `MatchJobUseCase::GLOBAL_DAILY_LIMIT` (100/day, `by: -> { "all" }`). Both controllers
  declare it with `scope: :job_match`, so they increment the same `rate-limit:job_match:global:all`
  key rather than the default per-controller one. Its `with:` renders a "try again tomorrow"
  message and a `job_match.budget_exhausted` error event tagged with `surface`. **Order is
  load-bearing**: `rate_limit` is a `before_action` that increments and then raises, so a per-IP
  rejection halts the chain before the global counter is touched. Declare the global limiter
  first and one abusive IP could drain everyone's budget. The global limiter also skips input
  `MatchJobUseCase.acceptable?` rejects, since that never reaches OpenAI; per-IP limits still count it.
  `schedule_meeting` gets the same treatment against spam, since each booking takes a real slot and
  mails whatever address it was given: after its per-IP limits (3/10 min and 3/day, same ordering
  rule, so draining the budget takes at least 4 IPs), a shared
  `BOOKING_DAILY_LIMIT` (10/day, `name: "schedule_meeting_global"`) whose `with:` emits
  `mcp.meeting.budget_exhausted`. Draining it blocks genuine bookings until tomorrow, which is
  why that event is error-level.
- **MCP server** (`Api::McpController`): builds a fresh `MCP::Server` + stateless
  `MCP::Server::Transports::StreamableHTTPTransport` per request (official `mcp` gem) and proxies
  its Rack `[status, headers, body]` triple straight through the Rails response (`self.status=`,
  `response.set_header`, `self.response_body=`) rather than using `render`, so both the plain-JSON
  and SSE shapes pass through untouched. The transport sets `dns_rebinding_protection: false` — the
  gem's default `Host`/`Origin` allow-listing guards a *loopback-bound* server, which this isn't:
  it's a public, unauthenticated, cookie-free endpoint called by arbitrary external MCP clients
  whose `Origin` values can't be enumerated, and `Host` is already validated by Rails'
  `config.hosts`. `set_cors_headers` reflects whatever `Origin` is present for the same reason —
  safe because the endpoint never sets `Access-Control-Allow-Credentials`. The 5 tools subclass
  `ApplicationTool < MCP::Tool`, the same template-method shape as `Api::BaseController`: its
  `call` records the agent connection under `tool_name`, runs the subclass's `perform` and
  JSON-encodes the result. They deliberately don't declare `required:` in their `input_schema`:
  the gem would short-circuit before calling the tool, but the connection is recorded *before*
  validating, even for calls that go on to fail. Validation happens inside the use cases. An
  `ArgumentError` goes to the subclass's `rejected` hook: `match_job` and `schedule_meeting`
  override it to emit their `.rejected` event and answer `error: true` at HTTP 200; the default
  re-raises, so a bug elsewhere still reaches `mcp.exception`.
- **Locale routing**: every user-facing page sits under `scope "/:locale"` (`en|pt-BR`), and
  `ApplicationController#switch_locale` reads `params[:locale]` generically, serving both the route
  segment and the `locale` field in the contact form's JSON body. The bare `/` has no locale, so
  `PagesController#root_redirect` 302s it to whatever `DetectLocaleUseCase` picks: `CF-IPCountry`
  first, then `Accept-Language` when there's no country (`XX`/`T1` count as none), then `:en`.
  Country *vetoes* `Accept-Language` rather than outranking it, and only `BR` maps to Portuguese —
  Portugal and the rest get English on purpose, since the one translation is Brazilian. Nothing is
  persisted, so a visitor who switches to `/en` is sent back to `/pt-BR` on their next bare-`/`
  entry; locale-scoped links (`root_path`) keep the locale they're already on. The redirect is
  `:found` with `Cache-Control: private, no-store` — a cached 301 would pin a browser to one
  language forever. Only `/` is detected, so canonical, `hreflang`, `x-default` and the sitemap
  need no geo awareness.
- **Privacy policy** (ADR 0001): `/:locale/privacy`, `PrivacyPolicyController#show`, sections as
  **Windows** like the home page. It names `SeoConfig::AUTHOR_NAME` as data controller, links
  `PrivacyPolicy::CONTACT_EMAIL` as a plain `mailto:` and lists the seven LGPD Art. 18 rights; all
  copy is in the locale files under `privacy_policy.*`. `PrivacyPolicy::VERSION`, an ISO date, is
  the one **policy version**: the page's "Last updated" (`l(..., format: :long)`), the sitemap's
  `<lastmod>` for that page (other pages keep `SITE_LAST_MODIFIED`) and, once it lands, the
  Privacy notice's cookie value, so bump it whenever the policy's substance changes. The footer
  links it on every page, the 404 included. Canonical and hreflang come from the layout.
- **404 page**: `config.exceptions_app` routes *only* 404s to `ErrorsController#not_found`; every
  other status still falls back to `public/*.html`, as does a 404 page that raises (reported via
  `Rails.error`, source `errors_controller`). There's no `/404` route and no catch-all.
  Locale comes from the original path's `/en|/pt-BR` prefix, else `detected_locale` (shared with
  `root_redirect`); unknown `/api/*` paths get JSON. Only reachable when
  `show_detailed_exceptions` is false, so dev shows the debug page — `spec/requests/errors_spec.rb`
  flips that per-example.
- **Agent-facing surface**: `/AGENTS.md` (prose, `text/markdown`) and `/llms.txt` (a link index in
  the [llmstxt.org](https://llmstxt.org) shape, `text/plain`) are two *different* bodies for two
  conventions, both in `config/agents.yml` and rendered by `AgentsContent`. Both lead with the MCP
  endpoint and its five tools and keep `POST /api/hire` as the fallback for clients that don't
  speak MCP. URLs are never typed by hand — they interpolate `%{site_url}`/`%{mcp_endpoint}`/
  `%{github_url}`/`%{linkedin_url}` from `SeoConfig`, so **a literal `%` in either body raises on
  render**. Two hand-written bodies means two chances to drift, so `spec/requests/static_spec.rb`
  guards both: every `Api::McpController::TOOLS` name must appear, and every `SeoConfig::SITE_URL`
  link must recognize under some HTTP verb.
- **RAG job-fit matcher** (study guide: [docs/RAG.md](docs/RAG.md)): a job description goes to
  `MatchJobUseCase`. It embeds the text with OpenAI (`text-embedding-3-small` at 1024 dimensions), takes the 8 nearest `KnowledgeChunk`s by cosine distance
  (`neighbor` gem), at most 2 per source title so one README can't fill the prompt, and sends them to `gpt-6-luna` (`OpenaiClient`, Responses API, plain REST) as numbered
  documents. There are no native citations for passed-in text, so a strict `RESPONSE_SCHEMA` forces a JSON reply of paragraphs
  with the document numbers behind each. Out-of-range numbers are dropped, and the rest map to a
  deduped source list. Only MCP gets the citations and sources: `POST /api/job_match` returns just the
  joined `summary` string, which is all the page shows. Refusals and content-filter stops raise
  `ArgumentError` (a 422); any other non-`completed` status raises `OpenaiClient::Error` (a 500). The corpus is built
  offline, by hand (`bin/rails knowledge:ingest`; there's no scheduled job), by `IngestKnowledgeUseCase` from `profile.yml` (en) and the READMEs in
  `config/knowledge.yml`. It's idempotent: a chunk is keyed by the SHA-256 of its source type, title, url and
  content (not `source_ref`, which shifts with position), so only changed chunks are re-embedded and chunks nothing produces any more are deleted. A README 404
  counts as "gone", but any other GitHub failure raises, so an outage can't wipe a repo's chunks.
  The Stimulus controller writes model output with `textContent` only, never `innerHTML`.
  `rescue_from` handlers run outside `switch_locale`, so `Api::FormController#localized`
  translates them via `request_locale`.
- **Layout and theme**: a subtle pixel-art (RPG) take on the Catppuccin palette. Pixel lives only in
  the frame: `font-pixel` (Pixelify Sans) for headings, labels and buttons, while running text stays in
  `font-sans` (Atkinson Hyperlegible Next). Borders are the `px-*` utilities in
  `app/assets/tailwind/application.css` — a box-shadow in four directions draws a border with notched
  corners, plus a stepped drop shadow — tuned per element via `--px-line`/`--px-ink`/`--px-drop`/
  `--px-step`, except `px-panel` (a **Window**) and `px-dialog` (a **Dialog box**), whose finishes are fixed. Shadows take no layout space, so framed elements need ~8px of room (`m-1`/`p-1` on
  the parent) or `overflow` clips them. Nothing rotates, motion moves in `steps()`, and the blink
  cursor stops under `prefers-reduced-motion`. Sprites are `svg_icon` entries drawn on a tiny grid
  with `shape-rendering="crispEdges"`. The theme is server-rendered
  from a `theme` cookie (`ThemeHelper::DEFAULT_THEME` is `frappe`, the dark one, and the OS setting
  is deliberately ignored), so the first paint is already themed. The favicon follows it too: `public/icon-frappe.svg` and `icon-latte.svg` are the header's VF badge drawn on a 16px grid, and `theme_controller.js` swaps the `<link>` on toggle. `favicon.ico`, the touch and manifest icons are Frappé only (static files can't follow the cookie), and `icon.png` is the badge without its frame, for the mailer header. Mobile is everything below
  `min-[640px]`: a 20px gutter instead of 32px. Section body paragraphs are justified from 640px up
  (`min-[640px]:text-justify`; narrower, justify opens rivers) with `hyphens-auto`, which relies on
  `<html lang>`. Body paragraphs span their container's full width; only the hero's
  paragraphs stay capped (58ch, beside the stat sheet), and its tagline stays left-aligned. The page is checked down to 320px. `main` is `overflow-x-clip`, so anything too wide is
  silently cut off rather than scrolling the page: measure element rects, don't trust `scrollWidth`.
  The experience map and the MCP tool menu are WAI-ARIA
  tablists sharing `tabs_controller.js`, styled off `aria-selected`. Every panel is a **Window**
  (`px-panel`, one fixed finish); code panels are **Terminal windows** whose title bar is
  `shared/_terminal_bar`; quotes and generated text sit in a flat **Dialog box** (see `GLOSSARY.md`).
- **Edge WAF (Cloudflare)**: production sits behind Cloudflare with **Block AI bots** on site-wide,
  which would 403 agent traffic before it reaches this app. `/api/mcp` is exempted by a
  dashboard-only Custom Rule (Skip) that must have **both** "All managed rules" and "All Super Bot
  Fight Mode Rules" checked — the AI-bots block runs under Bot Management, so checking only the
  first still 403s. It does *not* check "All rate limiting rules", so `/api/mcp` shares the single
  zone-wide edge rate limit. See [README's Cloudflare section](README.md#cloudflare) to verify.
- **Error monitoring (Sentry)**: `config/initializers/sentry.rb` reads the DSN from credentials
  rather than hardcoding it. There is deliberately no `enabled_patches = [:logger]`, so
  `Rails.logger` output is *not* mirrored into Sentry — application logs go to Better Stack and
  Sentry stays scoped to exceptions. The layout emits `Sentry.get_trace_propagation_meta` into
  `<head>`, ready for a browser-side SDK that isn't wired up yet.
- **Log drain + structured events (Better Stack)**: production only — dev/test never ship anywhere.
  Application logs are emitted with **Rails 8.1's `Rails.event.notify`**, never the `logtail-rails`
  API, so no app code names Logtail; the comments in `config/environments/production.rb`,
  `config/initializers/logtail.rb` and `event_reporter.rb` cover how each environment is wired.
  `ApplicationController#set_event_context` attaches `request_id`/`ip`/`path`/`user_agent` to every
  event in a request. PII never goes in a payload raw — `LogRedaction.contact` redacts it, and its
  key names are load-bearing (see the comment in `app/events/log_redaction.rb`).

  The events: `mcp.request`/`mcp.exception` (`config/initializers/mcp.rb`, covering all five
  tools), `mcp.meeting.booked`/`mcp.meeting.rejected` (`ScheduleMeetingTool`),
  `mcp.meeting.budget_exhausted` (`Api::McpController`), `api.error`/
  `api.rate_limited` (`Api::PublicController`, the latter extended per-endpoint via
  `rate_limited_event_payload`), `hire.request.received`/`hire.request.rejected`, and
  `contact.message.sent`/`.rejected`/`contact.rate_limited`/`contact.csrf_rejected`/`contact.error`,
  `job_match.completed`/`.rejected` (`JobMatchEvents.completed`, called by `Api::JobMatchesController` and
  `MatchJobTool` and told apart by `surface`) plus `job_match.rate_limited`/`.budget_exhausted`/`.csrf_rejected`/`.error`.
  Filter-parameter gotcha: any payload key containing `token` is `[FILTERED]`, hence
  `llm_input`/`llm_output` rather than `input_tokens`.
- **`@/` alias**: none — this is a standard Rails app, autoloaded via Zeitwerk from `app/*`. Every
  directory under `app/` (bar `assets`, `javascript`, `views`) is its own autoload root, so
  `app/use_cases/*.rb` and `app/events/*.rb` define *top-level* constants — `ScheduleMeetingUseCase`,
  `LogRedaction` — with no namespace. Adding a directory under `app/` needs no config change;
  nesting a file one level deeper does introduce a namespace.

## Testing

RSpec, with specs co-located by type under `spec/`, mirroring `app/` and `lib/`. Every production
file has a spec, bar two empty Rails base classes (`ApplicationRecord`, `ApplicationHelper`). Controllers are covered by `spec/requests/*` rather than controller specs (the one exception,
`spec/controllers/api/base_controller_spec.rb`, only pins the abstract hooks) —
Client-IP resolution behind Cloudflare (`trusted_proxies`) and `Api::BaseController`'s shared `rescue_from`
handlers are pinned in `spec/requests/api/telemetry_spec.rb` and `spec/requests/api/mcp_spec.rb`.

There are **no view specs** and `config.infer_spec_type_from_file_location!` stays commented out,
so a file under `spec/views/` wouldn't even get `type: :view` without saying so. Templates are
covered through the layer that renders them: mailer views by `spec/mailers/*` (eyeball them at
`/rails/mailers`, fed by `spec/mailers/previews/`), `sitemap.xml.erb`
by `spec/requests/static_spec.rb`, the contact form, job matcher, telemetry feed and theme toggle by
`spec/system/*`, and the
`<head>` SEO block by `spec/requests/pages_spec.rb` (JSON-LD, hreflang and canonical fail silently
— a broken one looks fine on the page). The rest of `app/views/` is smoke-covered only: it renders
during `get /en`, so a raise fails the suite, but nothing pins its content, since markup
assertions churn on cosmetic edits.

**Coverage**: SimpleCov is configured at the top of `spec/spec_helper.rb` (line *and* branch), so
a plain `bundle exec rspec` prints the numbers and writes `coverage/index.html`. It uses
`cover "{app,lib}/**/*.rb"` — not the deprecated `track_files` — because Zeitwerk doesn't
eager-load in test: without it a file no spec touches would be missing from the report instead of
counted as 0%, and `cover` additionally scopes the report to `app/` and `lib/`. The floor
(`minimum_coverage line: 99, branch: 98`) is a ratchet set just under the current numbers, and it
only applies to a whole-suite run: the config skips the check when an argument contains `spec/`.
That's a literal string test, so a filtered run with *no* path — `rspec -e "..."`,
`--only-failures`, `--next-failure` — still enforces the floor and fails on whatever the subset
happened to cover. A breach exits **2** with
`SimpleCov failed with exit 2 due to a coverage related error` *after* the specs have all passed —
it reads like a suite failure but isn't.

**Attack suite**: `spec/security/` is the one directory that doesn't mirror `app/`. It throws
hostile input at every public surface: prompt injection (through the real clients, with only
OpenAI's HTTP faked by `stub_openai` in `spec/support/openai_stubs.rb`), XSS, email injection, SQL
injection, CSRF and DoS. Each file sets its `type:` explicitly. Per-endpoint rate-limit counts and
missing-token CSRF stay in `spec/requests/*`; the suite covers what an attacker can make the app
*do or spend*. Add a case there when adding an endpoint or a new place input is echoed.

Nothing truncates the test database between runs, so a stray `RAILS_ENV=test bin/rails runner`
that writes a row will break the specs asserting absolute `AgentConnection` counts. Clean up after
ad-hoc runner use.

Use `travel_to` (`ActiveSupport::Testing::TimeHelpers`, included globally) for anything touching
`CheckAvailabilityUseCase` or `GetXpYearsUseCase` — both are date-sensitive.

## Code Style

Rubocop with `rubocop-rails-omakase` (Rails' default Omakase style — no custom `.rubocop.yml`
rules beyond what the generator added). Run `bin/rubocop -A` to auto-correct.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `Victor-Fiamoncini/my_linktree` (via `gh`). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
