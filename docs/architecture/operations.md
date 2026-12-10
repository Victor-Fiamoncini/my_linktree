# Edge, errors and logs

Cloudflare, Sentry, Better Stack, container logs and the `Rails.event` catalogue.

- **Edge WAF (Cloudflare)**: production sits behind Cloudflare with **Block AI bots** on site-wide,
  which would 403 agent traffic before it reaches this app. `/api/mcp` is exempted by a
  dashboard-only Custom Rule (Skip) that must have **both** "All managed rules" and "All Super Bot
  Fight Mode Rules" checked — the AI-bots block runs under Bot Management, so checking only the
  first still 403s. It does *not* check "All rate limiting rules", so `/api/mcp` shares the single
  zone-wide edge rate limit. See [README's Cloudflare section](../../README.md#cloudflare) to verify.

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
  event in a request. PII never goes in a `Rails.event` payload raw — `LogRedaction.contact` redacts it
  (Sentry is a different matter, see **Providers and personal data**), and its
  key names are load-bearing (see the comment in `app/events/log_redaction.rb`).

  The events: `mcp.request`/`mcp.exception` (`config/initializers/mcp.rb`, covering all five
  tools; an `mcp.exception` for a malformed request, `error_type` `invalid_params` or
  `invalid_request`, is the client's mistake, so it's `warn` and stays out of Sentry), `mcp.meeting.booked`/`mcp.meeting.rejected` (`ScheduleMeetingTool`),
  `mcp.meeting.budget_exhausted` (`Api::McpController`), `api.error`/
  `api.rate_limited` (`Api::PublicController`, the latter extended per-endpoint via
  `rate_limited_event_payload`), `hire.request.received`/`hire.request.rejected`, and
  `contact.message.sent`/`.rejected`/`contact.rate_limited`/`contact.csrf_rejected`/`contact.error`,
  `job_match.completed`/`.rejected` (`JobMatchEvents.completed`, called by `Api::JobMatchesController` and
  `MatchJobTool` and told apart by `surface`) plus `job_match.rate_limited`/`.budget_exhausted`/`.csrf_rejected`/`.error`.
  `booking.purged` (`PurgeExpiredBookingsJob`, daily) carries only the `deleted` count — no names
  or emails, since the bookings it reports on are already gone.
  `booking.calendar_synced` (`SyncBookingToCalendarUseCase`, run by `CalendarSyncJob`) carries only
  the `booking_id`: the **Calendar event** exists and its ID and Meet link are on the **Booking**.
  It waits for the Meet link: a pending conference is retried, not reported.
  `booking.calendar_sync_failed` (`CalendarSyncJob`, `error`) also carries only the `booking_id`:
  retries ran out (network errors, 5xx, 429, a Meet link still pending) or the failure is permanent
  (any other 4xx, a cancelled event behind a 409, a Meet request Google gave up on), so Victor
  creates the **Calendar event** by hand. An `error` event alone does *not* reach Sentry, so the
  job re-raises after emitting it and sentry-rails' ActiveJob integration captures the exception
  (its context is the job's arguments, the **Booking** as a GlobalID, never a name or email).
  Severity rides in the payload as `severity:` (`"info"`/`"warn"`/`"error"`), so specs assert it
  together with the rest of the payload.

  Filter-parameter gotcha: any payload key containing `token` is `[FILTERED]`, hence
  `llm_input`/`llm_output` rather than `input_tokens`.

- **Container logs (journald)**: Better Stack keeps 3 days, so the server's journal keeps the same
  lines for up to 30. Setup, checks and rollout order:
  [README's Container logs](../../README.md#container-logs). What not to undo:
  - **journald, not Docker's default driver.** The default erases a container's log when a deploy
    replaces it, and its limit is a size, so it can't back a stated retention period. The journal
    survives deploys and deletes by age.
  - **The proxy is configured apart.** Kamal's `logging` doesn't reach kamal-proxy, so its driver is
    in `proxy.run.options`. `log_max_size` there is blank on purpose: removed, Kamal adds its 10m
    default, and Docker refuses `max-size` with journald. `spec/config/deploy_spec.rb` pins both.
  - **STDOUT is a Logtail logger too**, so both copies carry the same JSON. Its level is set by hand
    (Rails skips broadcast loggers), or SQL with its values would reach the journal, and it borrows
    the main logger's tags, or `job` lines would lose their job ID. Specs never load
    `production.rb`: check a change by booting production locally with a dummy token.
  - **TLS verification stays on** for Better Stack: logtail before 0.1.24 skipped it.
    `spec/config/better_stack_spec.rb` fails if that returns.
  - **No request parameters in the log context.** The proxy already records query strings, hence
    "requested address" in the Privacy policy, but message bodies and raw emails stay out. That
    includes job arguments: `log_arguments` is off (`config/application.rb`), since a mail job's are
    the raw form fields. `spec/config/active_job_spec.rb` pins it.

- **Providers and personal data**: the Privacy policy's providers and retention text
  (`privacy_policy.*` in the locale files) states these facts, so a change here means a change
  there, and a `PrivacyPolicy::VERSION` bump.
  - **Cloudflare**: the edge for every request; sets `__cf_bm` (30 min) for bot management.
  - **Better Stack**: request logs and `Rails.event`s, ingested in **us-west-2**; free plan,
    **3-day** retention.
  - **The server's journal** (not a provider): the same lines plus kamal-proxy's request log, query
    strings included, for up to **30 days** (`MaxRetentionSec`, set on the server by hand).
  - **Sentry**: error reports, **US** ingest (`ingest.us.sentry.io`); free plan, **30-day**
    retention. `send_default_pii = true` (`config/initializers/sentry.rb`), so a report carries the
    request's IP, headers, cookies and body, raw: `filter_parameters` and `LogRedaction` don't
    reach it.
  - **OpenAI**: job-match text goes to `/v1/responses` and the embeddings endpoint, **US**.
    `OpenaiClient` doesn't send `store: false`, so OpenAI keeps the response for **30 days**.
  - **Resend**: contact, hire and meeting emails, **US**.
  - **Google Calendar** (ADR 0002): each **Booking**'s name, email and company, in a **Calendar
    event** on Victor's calendar, to send the invite and the Meet link; **US**. Kept until Victor
    deletes the event, so it outlives the **Booking** purge (`RETENTION_PERIOD`).
  - **Google Search Console**: verified outside the page; nothing runs on the site.
