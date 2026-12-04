# Credentials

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
The `google` block (development and production, optional) holds `client_id`, `client_secret`,
`refresh_token`, `calendar_id` and `send_updates` (`all`, `externalOnly` or `none`), read by
`GoogleCalendarClient` (ADR 0002). With any of them missing, `CalendarSyncJob` logs and skips, so a
**Booking** simply gets no **Calendar event**. Test has no `google` block; specs stub it with
`stub_google_credentials` (`spec/support/google_calendar_stubs.rb`).

There is no shared `config/credentials.yml.enc`/`config/master.key`: every environment has its own
file. **Gotcha**: the bare `bin/rails credentials:edit` edits the current `Rails.env`'s file
(default: `development`), and in an environment without one it silently creates a new shared pair.
Always pass `--environment`.

`config/database.yml`, the three mailers, and the `resend`/`sentry` initializers read these via
`Rails.application.credentials.dig(...)`. `test` keeps the ENV-based `default` anchor, whose
fallbacks already equal `compose.yml`'s, so its database config needs no credentials or env var.
Deploy-side secrets (`RAILS_MASTER_KEY`, `KAMAL_*`) are in [README](../README.md#deployment).
