# Creates the Booking's Calendar event on Victor's Google Calendar once the Booking is saved, so
# the booking request never waits on Google (ADR 0002).
#
# Google hiccups (network errors, 5xx, 429) and a Meet link that isn't ready yet are retried; a
# retry is safe because the event ID is derived from the Booking, so Google answers 409 instead of
# inviting the guest twice. When retries run out, or the failure is permanent, the job reports
# `booking.calendar_sync_failed` and re-raises, so sentry-rails' ActiveJob integration captures the
# error and Victor can create the Calendar event by hand before the call.
class CalendarSyncJob < ApplicationJob
  # Slots can be booked minutes ahead, so the alert has to come quickly: with polynomially_longer
  # backoff, 5 attempts give up about 6 minutes after the first.
  ATTEMPTS = 5

  queue_as :default

  # rescue_from tries the handlers declared last first, so the transient errors (a subclass, for
  # GoogleCalendarClient) reach retry_on before this catch-all.
  rescue_from GoogleCalendarClient::Error, SyncBookingToCalendarUseCase::Failed, with: :report_failure
  retry_on GoogleCalendarClient::TransientError, SyncBookingToCalendarUseCase::MeetLinkPending,
           attempts: ATTEMPTS, wait: :polynomially_longer do |job, error|
    job.report_failure(error)
  end

  def perform(booking)
    SyncBookingToCalendarUseCase.new.execute(booking:)
  end

  # Only the booking ID: the guest's name and email never go into an event or into Sentry's job context.
  def report_failure(error)
    Rails.event.notify("booking.calendar_sync_failed", severity: "error", booking_id: booking.id)

    raise error
  end

  private

  def booking = arguments.first
end
