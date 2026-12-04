require "rails_helper"

# A booking's name, company and email go to Google Calendar as the event title and attendee. They
# must reach Google only as JSON string values: no raw CRLF or markup in the request body, and
# nothing that could add fields to the event.
RSpec.describe "Calendar injection", type: :request do
  let(:headers) { { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" } }
  let(:crlf) { "Jane\r\nBcc: victim@evil.example\r\n\r\n\", \"attendees\": [{\"email\": \"victim@evil.example\"}]" }
  let(:markup) { %(<script>alert(1)</script><a href="https://evil.example">click</a>) }
  let(:raw_bodies) { [] }

  before do
    stub_google_credentials
    stub_google_calendar
    WebMock.after_request { |request, _| raw_bodies << request.body if request.uri.path.end_with?("/events") }
  end

  after { WebMock::CallbackRegistry.reset }

  around { |example| travel_to(Time.utc(2027, 3, 1, 12)) { example.run } }

  def rpc(name, arguments)
    { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name:, arguments: } }.to_json
  end

  def book_slot(arguments)
    post "/api/mcp", params: rpc("check_availability", {}), headers: headers
    slot = JSON.parse(response.parsed_body.dig("result", "content", 0, "text"))["slots"].first

    perform_enqueued_jobs { post "/api/mcp", params: rpc("schedule_meeting", arguments.merge(slot_start: slot)), headers: headers }
  end

  it "sends a CRLF or HTML name and company as escaped JSON values, unchanged" do
    book_slot(name: crlf, email: "jane@example.com", company: markup)

    body = raw_bodies.sole
    expect(body).not_to include("\r", "\n", "<script>", "<a ")

    event = JSON.parse(body)
    expect(event["summary"]).to eq("Victor Fiamoncini × #{crlf} (#{markup})")
    expect(event["attendees"]).to eq([ { "email" => "jane@example.com", "displayName" => crlf } ])
  end

  it "never sends a malformed email to Google: the Booking is refused first" do
    book_slot(name: "Jane", email: "jane@example.com\r\nBcc: victim@evil.example", company: nil)

    expect(Booking.count).to eq(0)
    expect(a_request(:any, /google/)).not_to have_been_made
  end

  it "escapes even a malformed email that bypassed validation into the row" do
    booking = Booking.create!(name: "Jane", email: "jane@example.com", slot_start: 1.day.from_now)
    booking.update_column(:email, "jane@example.com\r\n<script>\"}")

    CalendarSyncJob.perform_now(booking)

    expect(raw_bodies.sole).not_to include("\r", "\n", "<script>")
    expect(JSON.parse(raw_bodies.sole)["attendees"]).to eq([ { "email" => "jane@example.com\r\n<script>\"}", "displayName" => "Jane" } ])
  end
end
