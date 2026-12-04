require "rails_helper"

RSpec.describe "Privacy notice", type: :request do
  let(:page) { Nokogiri::HTML(response.body) }
  let(:notice) { page.at_css("[data-controller='privacy-notice']") }

  describe "on the home page" do
    it "renders with no cookie" do
      get "/en"

      expect(notice).to be_present
    end

    it "renders when the cookie holds an outdated policy version" do
      cookies[:privacy_notice] = "2000-01-01"

      get "/en"

      expect(notice).to be_present
    end

    it "is left out once the current policy version is stored" do
      cookies[:privacy_notice] = PrivacyPolicy::VERSION

      get "/en"

      expect(notice).to be_nil
    end

    it "is a labelled region with no modal semantics" do
      get "/en"

      expect(notice["role"]).to eq("region")
      label = page.at_css("##{notice['aria-labelledby']}")
      expect(label.text.squish).to be_present
      expect(notice["aria-modal"]).to be_nil
      expect(page.css("[role='dialog']")).to be_empty
    end

    it "hands the current policy version to the controller" do
      get "/en"

      expect(notice["data-privacy-notice-version-value"]).to eq(PrivacyPolicy::VERSION)
    end

    it "links to the Privacy policy and speaks English under /en" do
      get "/en"

      expect(notice.css("a").map { |link| link["href"] }).to include("/en/privacy")
      expect(notice.text).to include(I18n.t("shared.privacy_notice.body", locale: :en))
      expect(notice.at_css("button").text.squish).to eq("Got it")
    end

    it "links to the Privacy policy and speaks Portuguese under /pt-BR" do
      get "/pt-BR"

      expect(notice.css("a").map { |link| link["href"] }).to include("/pt-BR/privacy")
      expect(notice.text).to include(I18n.t("shared.privacy_notice.body", locale: :"pt-BR"))
      expect(notice.at_css("button").text.squish).to eq(I18n.t("shared.privacy_notice.dismiss", locale: :"pt-BR"))
    end
  end

  describe "on the 404 page" do
    around do |example|
      env_config = Rails.application.env_config
      original = env_config.slice("action_dispatch.show_detailed_exceptions", "action_dispatch.show_exceptions")
      env_config.merge!("action_dispatch.show_detailed_exceptions" => false, "action_dispatch.show_exceptions" => :all)
      example.run
    ensure
      env_config.merge!(original)
    end

    it "renders" do
      get "/en/nope"

      expect(response).to have_http_status(:not_found)
      expect(notice).to be_present
    end
  end

  describe "on the Privacy policy page" do
    it "never renders, even with no cookie" do
      get "/en/privacy"

      expect(notice).to be_nil
    end

    it "never renders with an outdated cookie either" do
      cookies[:privacy_notice] = "2000-01-01"

      get "/pt-BR/privacy"

      expect(notice).to be_nil
    end
  end
end
