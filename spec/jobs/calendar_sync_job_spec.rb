require "rails_helper"

RSpec.describe CalendarSyncJob, type: :job do
  let(:booking) { Booking.create!(name: "Jane Doe", email: "jane@example.com", slot_start: Time.utc(2027, 3, 3, 12)) }

  it "creates the Calendar event for the Booking when the google credentials are set" do
    stub_google_credentials
    stub_google_calendar

    described_class.perform_now(booking)

    expect(booking.reload.meet_url).to eq(GoogleCalendarStubs::MEET_URL)
  end

  it "skips without any HTTP request when the google credentials are missing, as in test" do
    described_class.perform_now(booking)

    expect(a_request(:any, /google/)).not_to have_been_made
    expect(booking.reload.google_event_id).to be_nil
  end
end
