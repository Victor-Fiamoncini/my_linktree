# Api controllers

The `Api::` hierarchy and rate limits. Read before adding or changing any JSON endpoint.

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

- **Personal data**: a new endpoint, field or tool argument that takes a person's data needs a
  row in `PrivacyPolicy::DATA_ITEMS` and its text in both locales (`docs/architecture/pages.md`),
  and any new provider it reaches needs a `PrivacyPolicy::PROVIDERS` entry and a line in
  `operations.md`'s **Providers and personal data**.
