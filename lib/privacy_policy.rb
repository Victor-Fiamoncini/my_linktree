# Facts about the Privacy policy that more than one place needs.
module PrivacyPolicy
  # The policy version: an ISO date, bumped whenever the policy's substance changes. The page shows
  # it as "Last updated", the sitemap as the page's <lastmod>, and the Privacy notice stores it as
  # its dismissal cookie, so a bump shows the notice again to everyone who had dismissed it.
  VERSION = "2026-12-04"

  # Where privacy requests go (LGPD Art. 18). A plain address, deliberately not the contact form.
  CONTACT_EMAIL = "victor.fiamoncini@gmail.com"

  # Every kind of personal data the site handles, in the order the policy lists it, each with its
  # LGPD legal basis: Art. 7, IX (legitimate interest), Art. 7, V (steps at the data subject's
  # request) or a preference the visitor chose. The wording lives in the locale files under
  # `privacy_policy.data.items.<key>` and `privacy_policy.data.bases.<basis>`.
  DATA_ITEMS = {
    session_cookie: :legitimate_interest,
    theme_cookie: :preference,
    privacy_notice_cookie: :preference,
    cloudflare_cookie: :legitimate_interest,
    request_logs: :legitimate_interest,
    error_reports: :legitimate_interest,
    contact_form: :data_subject_request,
    hire_requests: :data_subject_request,
    bookings: :data_subject_request,
    job_match: :data_subject_request
  }.freeze

  # Third parties that receive personal data (LGPD Art. 33), worded under
  # `privacy_policy.providers.items.<key>`. Each field may interpolate %{days}, the booking retention.
  PROVIDERS = %i[cloudflare better_stack sentry openai resend google_calendar].freeze

  def self.last_updated
    Date.iso8601(VERSION)
  end

  # Read from the purge job itself, so the policy's promise can't drift from what the job deletes.
  def self.booking_retention_days
    PurgeExpiredBookingsJob::RETENTION_PERIOD.in_days.round
  end
end
