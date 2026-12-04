# Plays Google for GoogleCalendarClient: the test environment has no `google` credentials, so
# specs that want a sync stub them in, then fake the token and Calendar endpoints.
module GoogleCalendarStubs
  GOOGLE_CREDENTIALS = {
    client_id: "client-id", client_secret: "client-secret", refresh_token: "refresh-token",
    calendar_id: "primary", send_updates: "all"
  }.freeze
  EVENTS_URL = "#{GoogleCalendarClient::API_BASE}/calendars/primary/events".freeze
  MEET_URL = "https://meet.google.com/abc-defg-hij".freeze

  def stub_google_credentials
    allow(Rails.application.credentials).to receive(:google).and_return(ActiveSupport::OrderedOptions.new.merge!(GOOGLE_CREDENTIALS))
  end

  # Returns the stub for the insert; the parsed insert bodies are appended to `inserted`.
  def stub_google_calendar(inserted: [], insert_status: 200)
    stub_request(:post, GoogleCalendarClient::TOKEN_ENDPOINT.to_s).to_return(body: { access_token: "access-token" }.to_json)
    stub_request(:get, %r{\A#{Regexp.escape(EVENTS_URL)}/[0-9a-v]+\z})
      .to_return { |request| { body: { id: request.uri.path.split("/").last, hangoutLink: MEET_URL }.to_json } }
    stub_request(:post, EVENTS_URL).with(query: hash_including({})).to_return do |request|
      inserted << JSON.parse(request.body)

      insert_status == 200 ? { body: inserted.last.merge("hangoutLink" => MEET_URL).to_json } : { status: insert_status, body: "{}" }
    end
  end
end

RSpec.configure do |config|
  config.include GoogleCalendarStubs
end
