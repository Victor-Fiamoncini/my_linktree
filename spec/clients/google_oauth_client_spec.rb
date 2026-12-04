require "rails_helper"

RSpec.describe GoogleOauthClient do
  subject(:client) { described_class.new(credentials: { client_id: "client-id", client_secret: "client-secret" }) }

  let(:token_endpoint) { GoogleCalendarClient::TOKEN_ENDPOINT.to_s }

  describe "#configured?" do
    it "is true with a client ID and secret, the refresh token being what it mints" do
      expect(client).to be_configured
    end

    it "is false with either missing, as with no google credentials at all" do
      expect(described_class.new(credentials: { client_id: "client-id" })).not_to be_configured
      expect(described_class.new).not_to be_configured
    end
  end

  describe "#consent_url" do
    it "asks for both Calendar permissions, offline access and a fresh consent" do
      url = URI(client.consent_url)
      params = Rack::Utils.parse_query(url.query)

      expect("#{url.scheme}://#{url.host}#{url.path}").to eq("https://accounts.google.com/o/oauth2/v2/auth")
      expect(params).to include(
        "client_id" => "client-id",
        "redirect_uri" => "http://localhost",
        "response_type" => "code",
        "scope" => "https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.freebusy",
        "access_type" => "offline",
        "prompt" => "consent"
      )
    end
  end

  describe "#refresh_token_for" do
    let!(:token_exchange) do
      stub_request(:post, token_endpoint)
        .with(body: { grant_type: "authorization_code", code: "4/0Ab-code", client_id: "client-id",
                      client_secret: "client-secret", redirect_uri: "http://localhost" })
        .to_return(body: { access_token: "access-token", refresh_token: "1//refresh-token" }.to_json)
    end

    it "swaps the pasted code for a refresh token" do
      expect(client.refresh_token_for("4/0Ab-code")).to eq("1//refresh-token")
      expect(token_exchange).to have_been_requested.once
    end

    it "takes the whole address-bar URL Google redirected to, decoding the code in it" do
      expect(client.refresh_token_for(" http://localhost/?code=4%2F0Ab-code&scope=calendar\n")).to eq("1//refresh-token")
      expect(client.refresh_token_for("localhost/?state=x&code=4%2F0Ab-code")).to eq("1//refresh-token")
    end

    it "raises with Google's reason when it rejects the code, e.g. one already used" do
      stub_request(:post, token_endpoint)
        .to_return(status: 400, body: { error: "invalid_grant", error_description: "Bad Request" }.to_json)

      expect { client.refresh_token_for("4/0Ab-code") }
        .to raise_error(GoogleOauthClient::Error, "Google token exchange failed with HTTP 400: invalid_grant (Bad Request)")
    end

    it "raises its own error when Google answers with a page that isn't JSON" do
      stub_request(:post, token_endpoint).to_return(status: 502, body: "<html>Bad Gateway</html>")

      expect { client.refresh_token_for("4/0Ab-code") }
        .to raise_error(GoogleOauthClient::Error, "Google token exchange failed with HTTP 502")
    end

    it "raises its own error when Google never answers" do
      stub_request(:post, token_endpoint).to_timeout

      expect { client.refresh_token_for("4/0Ab-code") }
        .to raise_error(GoogleOauthClient::Error, /Google token exchange failed: Net::OpenTimeout/)
    end

    it "raises when Google grants access without a refresh token" do
      stub_request(:post, token_endpoint).to_return(body: { access_token: "access-token" }.to_json)

      expect { client.refresh_token_for("4/0Ab-code") }
        .to raise_error(GoogleOauthClient::Error, /no refresh token/)
    end
  end
end
