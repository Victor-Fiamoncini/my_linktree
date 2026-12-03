# Facts about the Privacy policy that more than one place needs.
module PrivacyPolicy
  # The policy version: an ISO date, bumped whenever the policy's substance changes. The page shows
  # it as "Last updated", the sitemap as the page's <lastmod>, and the Privacy notice stores it as
  # its dismissal cookie, so a bump shows the notice again to everyone who had dismissed it.
  VERSION = "2026-12-03"

  # Where privacy requests go (LGPD Art. 18). A plain address, deliberately not the contact form.
  CONTACT_EMAIL = "victor.fiamoncini@gmail.com"

  def self.last_updated
    Date.iso8601(VERSION)
  end
end
