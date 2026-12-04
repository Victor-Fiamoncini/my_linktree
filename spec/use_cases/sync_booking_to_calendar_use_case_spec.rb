require "rails_helper"

RSpec.describe SyncBookingToCalendarUseCase do
  let(:use_case) { described_class.new(calendar_client: GoogleCalendarClient.new(credentials: GoogleCalendarStubs::GOOGLE_CREDENTIALS)) }
  let(:booking) { Booking.create!(name: "Jane Doe", email: "jane@example.com", company: "Acme", slot_start: Time.utc(2027, 3, 3, 12)) }
  let(:inserted) { [] }

  it "creates the Calendar event and records its ID and Meet link on the Booking" do
    stub_google_calendar(inserted:)

    use_case.execute(booking:)

    expect(booking.reload.google_event_id).to eq(inserted.sole["id"])
    expect(booking.meet_url).to eq(GoogleCalendarStubs::MEET_URL)
  end

  it "sends the title, the slot in Victor's timezone, the guest and a Meet request" do
    stub_google_calendar(inserted:)

    use_case.execute(booking:)

    event = inserted.sole
    expect(event["id"]).to match(/\A[0-9a-v]{5,1024}\z/)
    expect(event.except("id", "conferenceData")).to eq(
      "summary" => "Victor Fiamoncini × Jane Doe (Acme)",
      "description" => "Booked via my-linktree MCP.",
      "start" => { "dateTime" => "2027-03-03T09:00:00-03:00", "timeZone" => "America/Sao_Paulo" },
      "end" => { "dateTime" => "2027-03-03T09:30:00-03:00", "timeZone" => "America/Sao_Paulo" },
      "attendees" => [ { "email" => "jane@example.com", "displayName" => "Jane Doe" } ]
    )
    expect(event["conferenceData"]).to eq(
      "createRequest" => { "requestId" => event["id"], "conferenceSolutionKey" => { "type" => "hangoutsMeet" } }
    )
  end

  it "leaves the company out of the title when none was given" do
    stub_google_calendar(inserted:)
    booking.update!(company: nil)

    use_case.execute(booking:)

    expect(inserted.sole["summary"]).to eq("Victor Fiamoncini × Jane Doe")
  end

  it "derives a different event ID for each Booking" do
    stub_google_calendar(inserted:)
    other = Booking.create!(name: "Bob", email: "bob@example.com", slot_start: Time.utc(2027, 3, 3, 13))

    use_case.execute(booking:)
    use_case.execute(booking: other)

    expect(inserted.map { |event| event["id"] }.uniq.size).to eq(2)
  end

  it "treats a 409 as success: fetches the existing event for its Meet link and never inserts again" do
    insert = stub_google_calendar(inserted:, insert_status: 409)

    use_case.execute(booking:)

    expect(insert).to have_been_requested.once
    expect(booking.reload.google_event_id).to eq(inserted.sole["id"])
    expect(booking.meet_url).to eq(GoogleCalendarStubs::MEET_URL)
  end

  it "lets any other Google error propagate, leaving the Booking unsynced" do
    stub_google_calendar(inserted:, insert_status: 503)

    expect { use_case.execute(booking:) }.to raise_error(GoogleCalendarClient::Error) { |error| expect(error.status).to eq(503) }
    expect(booking.reload.google_event_id).to be_nil
  end

  it "reports booking.calendar_synced with only the booking ID" do
    stub_google_calendar(inserted:)

    event = find_event(captured_events { use_case.execute(booking:) }, "booking.calendar_synced")

    expect(event[:payload]).to eq(severity: "info", booking_id: booking.id)
  end

  context "without google credentials" do
    let(:use_case) { described_class.new(calendar_client: GoogleCalendarClient.new) }

    it "logs, skips and makes no HTTP request" do
      allow(Rails.logger).to receive(:info)

      events = captured_events { use_case.execute(booking:) }

      expect(Rails.logger).to have_received(:info).with(/skipped.*no google credentials/i)
      expect(a_request(:any, /google/)).not_to have_been_made
      expect(find_event(events, "booking.calendar_synced")).to be_nil
      expect(booking.reload.google_event_id).to be_nil
    end
  end
end
