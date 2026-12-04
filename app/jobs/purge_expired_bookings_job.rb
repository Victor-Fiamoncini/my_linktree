# Deletes bookings (name, email, company) once their slot is more than RETENTION_PERIOD in the
# past. Runs daily from config/recurring.yml in production.
class PurgeExpiredBookingsJob < ApplicationJob
  queue_as :default

  # How long a booking is kept after its slot. Public so the Privacy policy can state it from this
  # same value, and the promise and the behaviour can't drift apart.
  RETENTION_PERIOD = 90.days

  def perform
    deleted = Booking.where(slot_start: ...RETENTION_PERIOD.ago).delete_all

    Rails.event.notify("booking.purged", severity: "info", deleted:)
  end
end
