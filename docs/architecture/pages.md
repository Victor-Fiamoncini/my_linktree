# Pages, locales and errors

Locale routing, the Privacy policy, and the 404 page.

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
  copy is in the locale files under `privacy_policy.*`. The data table and the providers table
  (LGPD Art. 33) iterate `PrivacyPolicy::DATA_ITEMS` (key → legal basis) and
  `PrivacyPolicy::PROVIDERS`, so adding a row means a key there plus its text in both locales.
  The booking row's retention, and the Google provider row's mention of the purge, are
  interpolated from `PurgeExpiredBookingsJob::RETENTION_PERIOD` (`PrivacyPolicy.booking_retention_days`,
  passed as `%{days}` to each data row's retention and to every provider field), never typed. Provider regions, retention and what each
  receives come from `operations.md`'s **Providers and personal data**: keep the two in step. Both render through `privacy_policy/_table`: a
  real `<table>` from 768px up, labelled cards below it. `PrivacyPolicy::VERSION`, an ISO date, is
  the one **policy version**: the page's "Last updated", the sitemap's
  `<lastmod>` for that page (other pages keep `SITE_LAST_MODIFIED`) and the Privacy notice's
  cookie value, so bump it whenever the policy's substance changes. The footer
  links it on every page, the 404 included. Canonical and hreflang come from the layout.

- **Privacy notice** (ADR 0001): `shared/_privacy_notice`, rendered in `<body>` just before the
  footer in the main layout when `PrivacyNoticeHelper#show_privacy_notice?` says so: the `privacy_notice` cookie
  is missing or holds anything but `PrivacyPolicy::VERSION`, and the page isn't the Privacy policy
  itself. Deciding on the server means a returning visitor never sees it flash, and the 404 page
  gets it too since it uses the same layout. **Got it** runs `privacy_notice_controller.js`, which
  writes the cookie through `controllers/cookie.js`, like the theme cookie (path `/`, one year,
  `samesite=lax`, and `secure` over https only, so it still sets over plain http) and removes the
  element; there's deliberately no no-JS fallback. `data-turbo-temporary` keeps it out of Turbo's
  page cache, so pressing Back after dismissing can't bring a cached copy back. It informs and never asks: no Reject, no consent
  state. It's a labelled `role="region"`, never `role="dialog"`/`aria-modal`: no focus trap, no
  backdrop. It's `sticky bottom-*`, not `fixed`, so it floats while scrolling yet takes its own room,
  and nothing stays covered for good. That room is just above the footer, so the footer still ends
  the page: rendered after it, the room showed as an empty band below the footer (#67). It can't go
  inside `<footer>`, since a sticky element only floats within its parent. It counts as a third Dialog box on the home
  page (`spec/requests/windows_spec.rb`).

- **404 page**: `config.exceptions_app` routes *only* 404s to `ErrorsController#not_found`; every
  other status still falls back to `public/*.html`, as does a 404 page that raises (reported via
  `Rails.error`, source `errors_controller`). There's no `/404` route and no catch-all.
  Locale comes from the original path's `/en|/pt-BR` prefix, else `detected_locale` (shared with
  `root_redirect`); unknown `/api/*` paths get JSON. Only reachable when
  `show_detailed_exceptions` is false, so dev shows the debug page — `spec/requests/errors_spec.rb`
  flips that per-example.
