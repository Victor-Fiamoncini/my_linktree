require "rails_helper"
require "fugit"

RSpec.describe PurgeExpiredBookingsJob, type: :job do
  let(:now) { Time.zone.parse("2026-12-03 12:00") }

  def book(slot_start, email:)
    Booking.create!(name: "Jane Doe", email:, company: "Acme", slot_start:)
  end

  it "keeps bookings for 90 days after their slot" do
    expect(described_class::RETENTION_PERIOD).to eq(90.days)
  end

  it "runs daily in production through the Solid Queue recurring schedule" do
    task = Rails.application.config_for(:recurring, env: "production")[:purge_expired_bookings]

    expect(task).to include(class: described_class.name)
    expect(Fugit.parse(task[:schedule]).to_cron_s).to eq("0 4 * * *")
  end

  it "deletes bookings more than the retention period past their slot and keeps the rest" do
    travel_to(now) do
      expired = book(91.days.ago, email: "expired@example.com")
      recent = book(89.days.ago, email: "recent@example.com")
      upcoming = book(2.days.from_now, email: "upcoming@example.com")

      described_class.perform_now

      expect(Booking.exists?(expired.id)).to be(false)
      expect(Booking.where(id: [ recent.id, upcoming.id ]).count).to eq(2)
    end
  end

  it "reports booking.purged with the deleted count and no personal data" do
    travel_to(now) do
      book(91.days.ago, email: "first@example.com")
      book(120.days.ago, email: "second@example.com")
      book(1.day.ago, email: "kept@example.com")

      event = find_event(captured_events { described_class.perform_now }, "booking.purged")

      expect(event[:payload]).to eq(severity: "info", deleted: 2)
      expect(event[:payload].to_s).not_to include("Jane", "example.com", "Acme")
    end
  end

  it "reports booking.purged even when nothing expired" do
    travel_to(now) do
      book(1.day.from_now, email: "kept@example.com")

      event = find_event(captured_events { described_class.perform_now }, "booking.purged")

      expect(event[:payload]).to eq(severity: "info", deleted: 0)
    end
  end
end
