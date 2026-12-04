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

There is no shared `config/credentials.yml.enc`/`config/master.key`: every environment has its own
file. **Gotcha**: the bare `bin/rails credentials:edit` edits the current `Rails.env`'s file
(default: `development`), and in an environment without one it silently creates a new shared pair.
Always pass `--environment`.

`config/database.yml`, the three mailers, and the `resend`/`sentry` initializers read these via
`Rails.application.credentials.dig(...)`. `test` keeps the ENV-based `default` anchor, whose
fallbacks already equal `compose.yml`'s, so its database config needs no credentials or env var.
Deploy-side secrets (`RAILS_MASTER_KEY`, `KAMAL_*`) are in [README](../README.md#deployment).

## The `google` block

Development and production only; test has none, and specs stub it with `stub_google_credentials`
(`spec/support/google_calendar_stubs.rb`). `GoogleCalendarClient` reads all five keys to create
each **Booking**'s **Calendar event** (ADR 0002). With any of them missing, `CalendarSyncJob` logs
and skips, so a **Booking** simply gets no **Calendar event**. `bin/rails google:authorize`
(`GoogleOauthClient`) reads `client_id` and `client_secret` to mint the `refresh_token`.

| Key             | Development                                 | Production                         |
| --------------- | ------------------------------------------- | ---------------------------------- |
| `client_id`     | the Desktop app OAuth client's ID (step 1)  | the same                           |
| `client_secret` | that client's secret (step 1)               | the same                           |
| `refresh_token` | printed by `google:authorize` (step 4)      | printed by its own run (step 4)    |
| `calendar_id`   | the "My Linktree" calendar's ID (step 3)    | the same                           |
| `send_updates`  | `none`: never email a real guest            | `all`: the guest gets the invite   |

`send_updates` is passed to Google as `sendUpdates`, so `externalOnly` works too.

### Google Cloud Console setup

Done once, by Victor, signed in as the Gmail account that owns the calendar.

1. **Create an OAuth client of type "Desktop app".** In a Google Cloud project, enable the
   Google Calendar API (APIs & Services → Library). Google won't create a client before the
   project has a consent screen, so set one up first (Google Auth Platform → Branding): any app
   name, Victor's email as support and developer contact, audience **External** (a Gmail account
   can't pick Internal). Then create the client under Google Auth Platform → Clients → Create
   client → Application type "Desktop app". Its client ID and secret go into both environments' `google` block. "Desktop app" is
   what lets `google:authorize` redirect to `http://localhost` without registering a redirect URI.
2. **Publish the OAuth app as "In production".** On the OAuth consent screen (Google Auth
   Platform → Audience), press "Publish app". Leave it unverified: verification is for apps other
   people sign in to, and only Victor ever will. **This step is not optional**: while the app is
   in "Testing", Google expires its refresh tokens after 7 days, and every Calendar sync would then
   start failing a week after setup. Being unverified only means the consent page in step 4 warns
   "Google hasn't verified this app": choose Advanced → "Go to … (unsafe)" to continue.
3. **Create the "My Linktree" calendar and get its ID.** In Google Calendar, Other calendars → +
   → Create new calendar, named "My Linktree". Its ID is under the calendar's Settings →
   Integrate calendar → Calendar ID (it ends in `@group.calendar.google.com`), not the iCal
   address next to it. Both environments use it as `calendar_id`, so **Bookings** stay off the
   main calendar; `send_updates: none` is what keeps local testing from emailing a guest.
4. **Run `google:authorize` once per environment.** For each of `development` and `production`:

   ```bash
   bin/rails credentials:edit --environment development   # add client_id and client_secret
   RAILS_ENV=development bin/rails google:authorize        # prints the refresh token
   bin/rails credentials:edit --environment development   # add refresh_token, calendar_id, send_updates
   ```

   The task prints a consent URL asking for `calendar.events` and `calendar.freebusy`. Open it,
   allow access, and Google sends the browser to `http://localhost`, which fails to load: that is
   expected. Paste the address-bar URL (or just its `code`) back into the task. A code works once
   and expires within minutes, so if Google answers `invalid_grant`, run the task again. Always
   pass `--environment` to `credentials:edit` (see the gotcha above). For production, run the same
   three commands locally with `--environment production` / `RAILS_ENV=production`, with
   `config/credentials/production.key` present (the task boots the app but never touches the
   database), then deploy.
