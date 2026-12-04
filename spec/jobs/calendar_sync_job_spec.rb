require "rails_helper"

RSpec.describe CalendarSyncJob, type: :job do
  let(:booking) { Booking.create!(name: "Jane Doe", email: "jane@example.com", slot_start: Time.utc(2027, 3, 3, 12)) }
  let(:inserted) { [] }

  def sync_failed_event(events) = find_event(events, "booking.calendar_sync_failed")

  # Runs the job and every retry it enqueues. The Rails test helper wraps an error that escapes the
  # job in a Minitest::UnexpectedError; unwrap it so specs see what Sentry would.
  def perform_with_retries
    perform_enqueued_jobs { described_class.perform_later(booking) }
  rescue Minitest::UnexpectedError => wrapped
    raise wrapped.error
  end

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

  context "with google credentials" do
    before { stub_google_credentials }

    it "retries a 5xx or a 429, and a later success saves the event ID and Meet link" do
      stub_google_calendar(inserted:, insert: [ 503, 429, :created ])

      events = captured_events { perform_with_retries }

      expect(inserted.size).to eq(3)
      expect(booking.reload.google_event_id).to eq(inserted.last["id"])
      expect(booking.meet_url).to eq(GoogleCalendarStubs::MEET_URL)
      expect(sync_failed_event(events)).to be_nil
    end

    it "retries a network failure" do
      stub_google_calendar(inserted:)
      stub_request(:post, GoogleCalendarStubs::EVENTS_URL).with(query: hash_including({})).to_timeout.then
        .to_return { |request| { body: JSON.parse(request.body).merge("hangoutLink" => GoogleCalendarStubs::MEET_URL).to_json } }

      perform_with_retries

      expect(booking.reload.meet_url).to eq(GoogleCalendarStubs::MEET_URL)
    end

    it "retries while the Meet link is pending, then reports the sync once the link is saved" do
      stub_google_calendar(inserted:, insert: [ :pending, 409 ], fetch: [ :pending, :created ])

      events = captured_events { perform_with_retries }

      expect(booking.reload.meet_url).to eq(GoogleCalendarStubs::MEET_URL)
      expect(find_event(events, "booking.calendar_synced")[:payload]).to eq(severity: "info", booking_id: booking.id)
    end

    it "gives up after #{described_class::ATTEMPTS} attempts, reporting booking.calendar_sync_failed with only the booking ID" do
      stub_google_calendar(inserted:, insert: 503)

      events = captured_events do
        expect { perform_with_retries }
          .to raise_error(GoogleCalendarClient::TransientError)
      end

      expect(inserted.size).to eq(described_class::ATTEMPTS)
      expect(sync_failed_event(events)[:payload]).to eq(severity: "error", booking_id: booking.id)
      expect(booking.reload.google_event_id).to be_nil
    end

    it "fails a permanent 4xx at once, without retrying" do
      stub_google_calendar(inserted:, insert: 403)

      events = captured_events do
        expect { perform_with_retries }
          .to raise_error(GoogleCalendarClient::Error) { |error| expect(error.status).to eq(403) }
      end

      expect(inserted.size).to eq(1)
      expect(sync_failed_event(events)[:payload]).to eq(severity: "error", booking_id: booking.id)
    end

    it "fails at once when the event behind a 409 was cancelled, and never records it as synced" do
      stub_google_calendar(inserted:, insert: 409, fetch: :cancelled)

      events = captured_events do
        expect { perform_with_retries }
          .to raise_error(SyncBookingToCalendarUseCase::Failed)
      end

      expect(inserted.size).to eq(1)
      expect(sync_failed_event(events)[:payload]).to eq(severity: "error", booking_id: booking.id)
      expect(find_event(events, "booking.calendar_synced")).to be_nil
      expect(booking.reload.google_event_id).to be_nil
    end
  end
end
