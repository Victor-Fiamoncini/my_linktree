require "rails_helper"

RSpec.describe GoogleCalendarClient do
  subject(:client) { described_class.new(credentials: credentials) }

  let(:credentials) do
    { client_id: "client-id", client_secret: "client-secret", refresh_token: "refresh-token",
      calendar_id: "victor@example.com", send_updates: "all" }
  end
  let(:events_url) { "https://www.googleapis.com/calendar/v3/calendars/victor%40example.com/events" }

  before do
    stub_request(:post, described_class::TOKEN_ENDPOINT.to_s)
      .with(body: { grant_type: "refresh_token", client_id: "client-id", client_secret: "client-secret", refresh_token: "refresh-token" })
      .to_return(body: { access_token: "access-token", expires_in: 3599 }.to_json)
  end

  describe "#configured?" do
    it "is true when every key is present" do
      expect(client).to be_configured
    end

    it "is false when any key is missing" do
      expect(described_class.new(credentials: credentials.except(:refresh_token))).not_to be_configured
    end

    it "is false with no google credentials at all, as in the test environment" do
      expect(described_class.new).not_to be_configured
    end
  end

  describe "#insert_event" do
    it "exchanges the refresh token, then inserts with a Meet link and sendUpdates from credentials" do
      insert = stub_request(:post, events_url)
        .with(
          query: { conferenceDataVersion: "1", sendUpdates: "all" },
          headers: { "Authorization" => "Bearer access-token", "Content-Type" => "application/json" },
          body: { id: "abc123", summary: "Hello" }.to_json
        )
        .to_return(body: { id: "abc123", hangoutLink: "https://meet.google.com/abc-defg-hij" }.to_json)

      expect(client.insert_event(id: "abc123", summary: "Hello"))
        .to eq("id" => "abc123", "hangoutLink" => "https://meet.google.com/abc-defg-hij")
      expect(insert).to have_been_requested.once
    end

    it "raises an error that keeps the HTTP status on a non-2xx response" do
      stub_request(:post, events_url).with(query: hash_including({})).to_return(status: 409, body: "{}")

      expect { client.insert_event(id: "abc123") }
        .to raise_error(GoogleCalendarClient::Error) { |error| expect(error.status).to eq(409) }
    end

    it "raises a TransientError for a 5xx or a 429, which are worth retrying" do
      [ 500, 503, 429 ].each do |status|
        stub_request(:post, events_url).with(query: hash_including({})).to_return(status:, body: "{}")

        expect { client.insert_event(id: "abc123") }
          .to raise_error(GoogleCalendarClient::TransientError) { |error| expect(error.status).to eq(status) }
      end
    end

    it "raises a plain Error, not a TransientError, for any other 4xx" do
      stub_request(:post, events_url).with(query: hash_including({})).to_return(status: 403, body: "{}")

      expect { client.insert_event(id: "abc123") }.to raise_error(GoogleCalendarClient::Error) { |error|
        expect(error).not_to be_a(GoogleCalendarClient::TransientError)
      }
    end

    it "turns a network failure into a TransientError without a status" do
      stub_request(:post, events_url).with(query: hash_including({})).to_timeout

      expect { client.insert_event(id: "abc123") }
        .to raise_error(GoogleCalendarClient::TransientError, /Calendar event insert failed/) { |error| expect(error.status).to be_nil }
    end

    it "raises with the status when the token exchange fails" do
      stub_request(:post, described_class::TOKEN_ENDPOINT.to_s).to_return(status: 400, body: "{}")

      expect { client.insert_event(id: "abc123") }
        .to raise_error(GoogleCalendarClient::Error, /HTTP 400/) { |error| expect(error.status).to eq(400) }
    end
  end

  describe "#get_event" do
    it "fetches one event by ID" do
      stub_request(:get, "#{events_url}/abc123")
        .with(headers: { "Authorization" => "Bearer access-token" })
        .to_return(body: { id: "abc123", hangoutLink: "https://meet.google.com/abc-defg-hij" }.to_json)

      expect(client.get_event("abc123")).to include("hangoutLink" => "https://meet.google.com/abc-defg-hij")
    end
  end
end
