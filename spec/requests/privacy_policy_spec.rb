require "rails_helper"

RSpec.describe "PrivacyPolicy", type: :request do
  let(:page) { Nokogiri::HTML(response.body) }

  it "renders the Privacy policy in English" do
    get "/en/privacy"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('<html lang="en"')
    expect(page.at("h1").text).to eq("Privacy Policy")
    expect(page.text).to include("Victor Fiamoncini")
    expect(page.text).to include("Your rights")
  end

  it "renders the Privacy policy in Portuguese" do
    get "/pt-BR/privacy"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('<html lang="pt-BR"')
    expect(page.at("h1").text).to eq("Política de Privacidade")
    expect(page.text).to include("Victor Fiamoncini")
    expect(page.text).to include("Seus direitos")
    expect(page.css("#rights li").size).to eq(7)
    expect(page.css("main a[href]").map { |link| link["href"] }).to include("mailto:victor.fiamoncini@gmail.com")
  end

  it "gives a plain mailto: link for privacy requests" do
    get "/en/privacy"

    expect(page.css("main a[href]").map { |link| link["href"] }).to include("mailto:victor.fiamoncini@gmail.com")
  end

  # LGPD Art. 18: confirmation, access, correction, deletion, portability, sharing, ANPD.
  it "lists the seven LGPD rights" do
    get "/en/privacy"

    rights = page.css("#rights li").map { |item| item.text.squish }

    expect(rights.size).to eq(7)
    expect(rights.join(" ")).to include("ANPD")
  end

  it "dates the policy from its version, in the page's language" do
    stub_const("PrivacyPolicy::VERSION", "2026-12-03")

    get "/en/privacy"
    expect(page.text).to include("Last updated: December 3, 2026")

    get "/pt-BR/privacy"
    expect(Nokogiri::HTML(response.body).text).to include("Última atualização: 3 de dezembro de 2026")
  end

  describe "SEO tags" do
    let(:head) { page.at("head") }

    it "canonicalizes to the requested locale and points hreflang at each locale's page" do
      get "/pt-BR/privacy"

      alternates = head.css('link[rel="alternate"]').to_h { |link| [ link["hreflang"], link["href"] ] }

      expect(head.at('link[rel="canonical"]')["href"]).to eq("#{SeoConfig::SITE_URL}/pt-BR/privacy")
      expect(alternates).to eq(
        "en" => "#{SeoConfig::SITE_URL}/en/privacy",
        "pt-BR" => "#{SeoConfig::SITE_URL}/pt-BR/privacy",
        "x-default" => "#{SeoConfig::SITE_URL}/en/privacy"
      )
    end
  end

  describe "the footer link" do
    {
      "/en" => "/en/privacy",
      "/pt-BR" => "/pt-BR/privacy",
      "/pt-BR/telemetry" => "/pt-BR/privacy",
      "/en/privacy" => "/en/privacy"
    }.each do |path, target|
      it "links #{path} to #{target}" do
        get path

        expect(page.css("footer a").map { |link| link["href"] }).to include(target)
      end
    end
  end
end
