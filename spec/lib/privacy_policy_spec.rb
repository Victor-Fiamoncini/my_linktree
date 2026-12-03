require "rails_helper"

# VERSION doubles as the sitemap's <lastmod> and the Privacy notice's cookie value, where a
# malformed value fails silently rather than raising.
RSpec.describe PrivacyPolicy do
  it "keeps VERSION a real date that isn't in the future" do
    expect(described_class.last_updated).to be_a(Date)
    expect(described_class.last_updated).to be <= Date.current
  end

  it "parses VERSION as the last-updated date" do
    stub_const("PrivacyPolicy::VERSION", "2026-01-15")

    expect(described_class.last_updated).to eq(Date.new(2026, 1, 15))
  end
end
