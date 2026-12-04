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
  #
  # `insert` and `fetch` script what Google answers, one outcome per call (the last one repeats):
  # `:created` (an event with its Meet link), `:pending` (the Meet link isn't ready yet),
  # `:conference_failed` (Google gave up on the Meet link), `:cancelled` (an event Victor deleted),
  # or an Integer HTTP error status.
  def stub_google_calendar(inserted: [], insert: :created, fetch: :created)
    inserts = Array(insert).dup
    fetches = Array(fetch).dup

    stub_request(:post, GoogleCalendarClient::TOKEN_ENDPOINT.to_s).to_return(body: { access_token: "access-token" }.to_json)
    stub_request(:get, %r{\A#{Regexp.escape(EVENTS_URL)}/[0-9a-v]+\z}).to_return do |request|
      google_answer(next_outcome(fetches), "id" => request.uri.path.split("/").last)
    end
    stub_request(:post, EVENTS_URL).with(query: hash_including({})).to_return do |request|
      inserted << JSON.parse(request.body)

      google_answer(next_outcome(inserts), inserted.last)
    end
  end

  private

  def next_outcome(outcomes) = outcomes.size > 1 ? outcomes.shift : outcomes.first

  def google_answer(outcome, event)
    return { status: outcome, body: "{}" } if outcome.is_a?(Integer)

    body =
      case outcome
      when :created then event.merge("status" => "confirmed", "hangoutLink" => MEET_URL)
      when :cancelled then event.merge("status" => "cancelled", "hangoutLink" => MEET_URL)
      when :pending then event.merge("status" => "confirmed", "conferenceData" => conference_status("pending"))
      when :conference_failed then event.merge("status" => "confirmed", "conferenceData" => conference_status("failure"))
      else raise ArgumentError, "unknown Google outcome #{outcome.inspect}"
      end

    { body: body.to_json }
  end

  def conference_status(status_code)
    { "createRequest" => { "status" => { "statusCode" => status_code } } }
  end
end

RSpec.configure do |config|
  config.include GoogleCalendarStubs
end
