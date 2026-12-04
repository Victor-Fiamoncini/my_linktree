# Creates the Booking's Calendar event on Victor's Google Calendar once the Booking is saved, so
# the booking request never waits on Google (ADR 0002).
class CalendarSyncJob < ApplicationJob
  queue_as :default

  def perform(booking)
    SyncBookingToCalendarUseCase.new.execute(booking:)
  end
end
