# App structure

Where business logic lives, how it fails, and how Zeitwerk names it.

- **Use cases** (`app/use_cases/`) contain all business logic and have no controller/view
  dependency. They're unit-tested in isolation with doubles/instance_doubles for collaborators.
  `GetProfileUseCase` and `ListServicesUseCase` load `config/profile.yml` directly via
  `Rails.application.config_for(:profile)` — there's no `ConfigDatabase` wrapper class.

- **Jobs** (`app/jobs/`) are entry points, like controllers and MCP tools. A job may hold one query
  and the event that reports it (`PurgeExpiredBookingsJob`); once it branches or needs a
  collaborator, move the logic into a use case and have the job call it.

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

- **Retry signals from background work**: the one place errors form a small hierarchy. The
  calendar sync's errors tell `CalendarSyncJob` whether to retry, so they're classes rather than
  messages: `GoogleCalendarClient::TransientError` (a 5xx, a 429, a network failure) subclasses
  `GoogleCalendarClient::Error` (anything else), and `SyncBookingToCalendarUseCase` raises
  `MeetLinkPending` (retry) or `Failed` (give up). Retry policy lives in the job, via ActiveJob's
  `retry_on`/`rescue_from`; the use case only says what happened.
- **`@/` alias**: none — this is a standard Rails app, autoloaded via Zeitwerk from `app/*`. Every
  directory under `app/` (bar `assets`, `javascript`, `views`) is its own autoload root, so
  `app/use_cases/*.rb` and `app/events/*.rb` define *top-level* constants — `ScheduleMeetingUseCase`,
  `LogRedaction` — with no namespace. Adding a directory under `app/` needs no config change;
  nesting a file one level deeper does introduce a namespace.
