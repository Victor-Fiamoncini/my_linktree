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
  copy is in the locale files under `privacy_policy.*`. `PrivacyPolicy::VERSION`, an ISO date, is
  the one **policy version**: the page's "Last updated", the sitemap's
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
