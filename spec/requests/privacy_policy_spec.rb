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

  describe "the data table" do
    def data_rows(page)
      page.css("#data tbody tr").map { |row| row.css("th, td").map { |cell| cell.text.squish } }
    end

    %w[en pt-BR].each do |locale|
      it "lists every kind of personal data with a purpose, a legal basis and a retention in #{locale}" do
        get "/#{locale}/privacy"

        rows = data_rows(page)

        expect(rows.size).to eq(10)
        expect(rows).to all(satisfy { |cells| cells.size == 4 && cells.none?(&:blank?) })
        expect(rows.map(&:first).join(" ")).to include("_my_linktree_session", "theme", "privacy_notice", "__cf_bm")
      end
    end

    it "pairs each item with an LGPD legal basis" do
      get "/en/privacy"

      bases = data_rows(page).map { |cells| cells[2] }

      expect(bases).to all(match(/Art\. 7, IX|Art\. 7, V|preference/))
      expect(bases.join(" ")).to include("Art. 7, IX", "Art. 7, V", "preference")
    end

    {
      "en" => [ "Request logs", "requested address", "3 days at Better Stack", "up to 30 days on this site's own server" ],
      "pt-BR" => [ "Logs de requisição", "endereço acessado", "3 dias na Better Stack", "até 30 dias no próprio servidor do site" ]
    }.each do |locale, (item, address, better_stack, server)|
      it "says request logs hold the requested address and how long each place keeps them in #{locale}" do
        get "/#{locale}/privacy"

        name, _purpose, _basis, retention = data_rows(page).find { |cells| cells.first.start_with?(item) }

        expect(name).to include(address)
        expect(retention).to include(better_stack, server)
      end
    end

    it "states the booking retention from the purge job's constant, not a hard-coded number" do
      stub_const("PurgeExpiredBookingsJob::RETENTION_PERIOD", 37.days)

      get "/en/privacy"
      expect(page.at("#data").text).to include("37 days after the meeting")

      get "/pt-BR/privacy"
      expect(Nokogiri::HTML(response.body).at("#data").text).to include("37 dias após a reunião")
    end
  end

  describe "the providers table (LGPD Art. 33)" do
    {
      "en" => { "Cloudflare" => "Global network", "Better Stack" => "United States", "Sentry" => "United States",
                "OpenAI" => "United States", "Resend" => "United States", "Google Calendar" => "United States" },
      "pt-BR" => { "Cloudflare" => "Rede global", "Better Stack" => "Estados Unidos", "Sentry" => "Estados Unidos",
                   "OpenAI" => "Estados Unidos", "Resend" => "Estados Unidos", "Google Agenda" => "Estados Unidos" }
    }.each do |locale, countries|
      it "names every provider with the country where each processes data in #{locale}" do
        get "/#{locale}/privacy"

        rows = page.css("#providers tbody tr").to_h do |row|
          cells = row.css("th, td").map { |cell| cell.text.squish }
          [ cells.first, cells.last ]
        end

        expect(rows.keys).to eq(countries.keys)
        countries.each { |name, country| expect(rows[name]).to include(country) }
      end
    end

    # ADR 0002: each Booking is mirrored as a Calendar event on Victor's Google Calendar.
    {
      "en" => [ "Google Calendar", [ "name, email and company", "Google Meet link", "until Victor deletes the event", "37 days after the meeting" ] ],
      "pt-BR" => [ "Google Agenda", [ "nome, o e-mail e a empresa", "link do Google Meet", "até o Victor apagar o evento", "37 dias após a reunião" ] ]
    }.each do |locale, (name, phrases)|
      it "says what Google receives from a booking, why, and that its copy outlives the purge in #{locale}" do
        stub_const("PurgeExpiredBookingsJob::RETENTION_PERIOD", 37.days)

        get "/#{locale}/privacy"

        google = page.css("#providers tbody tr").find { |row| row.at("th").text.squish == name }

        expect(google.text.squish).to include(*phrases)
      end
    end

    it "says Google Search Console runs nothing on the site" do
      get "/en/privacy"

      expect(page.at("#providers").text.squish).to include("Google Search Console", "runs nothing on this site")

      get "/pt-BR/privacy"
      expect(Nokogiri::HTML(response.body).at("#providers").text.squish).to include("Google Search Console", "não executa nada neste site")
    end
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
