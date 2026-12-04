# Testing

RSpec, with specs co-located by type under `spec/`, mirroring `app/` and `lib/`. Every production
file has a spec, bar two empty Rails base classes (`ApplicationRecord`, `ApplicationHelper`). Controllers are covered by `spec/requests/*` rather than controller specs (the one exception,
`spec/controllers/api/base_controller_spec.rb`, only pins the abstract hooks) —
Client-IP resolution behind Cloudflare (`trusted_proxies`) and `Api::BaseController`'s shared `rescue_from`
handlers are pinned in `spec/requests/api/telemetry_spec.rb` and `spec/requests/api/mcp_spec.rb`.

There are **no view specs** and `config.infer_spec_type_from_file_location!` stays commented out,
so a file under `spec/views/` wouldn't even get `type: :view` without saying so. Templates are
covered through the layer that renders them: mailer views by `spec/mailers/*` (eyeball them at
`/rails/mailers`, fed by `spec/mailers/previews/`), `sitemap.xml.erb`
by `spec/requests/static_spec.rb`, anything with client-side behaviour by `spec/system/*`, and the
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

**Scripts**: `spec/bin/` covers the `bin/` scripts that carry their own logic (today
`bin/check-generator-note`), running each as a subprocess in a throwaway git repository. SimpleCov
only counts `app/` and `lib/`, so these specs don't move the coverage numbers.

Nothing truncates the test database between runs, so a stray `RAILS_ENV=test bin/rails runner`
that writes a row will break the specs asserting absolute `AgentConnection` counts. Clean up after
ad-hoc runner use.

Use `travel_to` (`ActiveSupport::Testing::TimeHelpers`, included globally) for anything touching
`CheckAvailabilityUseCase`, `GetXpYearsUseCase` or `PurgeExpiredBookingsJob` — all are
date-sensitive.
