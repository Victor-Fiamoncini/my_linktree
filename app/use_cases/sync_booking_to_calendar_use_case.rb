# Mirrors a Booking as a Calendar event on Victor's Google Calendar, with a Meet link and an invite
# for the guest (ADR 0002). The Booking stays the source of truth; this runs after it is saved.
class SyncBookingToCalendarUseCase
  DESCRIPTION = "Booked via my-linktree MCP.".freeze

  # The event exists but Google hasn't attached the Meet link yet: try again later.
  class MeetLinkPending < StandardError; end

  # The event can't be synced by trying again: Victor creates it by hand.
  class Failed < StandardError; end

  def initialize(calendar_client: GoogleCalendarClient.new, availability_config: Rails.application.config_for(:availability))
    @calendar_client = calendar_client
    @availability_config = availability_config
  end

  def execute(booking:)
    unless @calendar_client.configured?
      Rails.logger.info("[SyncBookingToCalendarUseCase] skipped booking #{booking.id}: no google credentials")
      return
    end

    event_id = event_id_for(booking)
    event = insert_once(event_id, event_body(booking, event_id))
    meet_url = synced_meet_url!(event)

    # The event exists at Google now, so record it without re-running the guest's validations: a
    # row that no longer passes them must not lose track of its Calendar event.
    booking.update_columns(google_event_id: event.fetch("id"), meet_url:)
    Rails.event.notify("booking.calendar_synced", severity: "info", booking_id: booking.id)
  end

  private

  # A 409 means an earlier attempt already created the event under this ID: fetch it instead of
  # inserting again, so a retry never sends the guest a second invite.
  def insert_once(event_id, body)
    @calendar_client.insert_event(body)
  rescue GoogleCalendarClient::Error => error
    raise unless error.status == 409

    @calendar_client.get_event(event_id)
  end

  # Only an event that still stands, with its Meet link, counts as synced. Google keeps a deleted
  # event's ID, so the event a 409 points at may be one Victor removed.
  # Returns the Meet link, or raises when the event doesn't count as synced yet (MeetLinkPending)
  # or never will (Failed).
  def synced_meet_url!(event)
    raise Failed, "Calendar event #{event["id"]} was cancelled" if event["status"] == "cancelled"
    return event["hangoutLink"] if event["hangoutLink"].present?

    conference_status = event.dig("conferenceData", "createRequest", "status", "statusCode")
    raise MeetLinkPending, "Meet link for Calendar event #{event["id"]} is pending" if conference_status == "pending"

    raise Failed, "Calendar event #{event["id"]} has no Meet link (conference #{conference_status || "missing"})"
  end

  # Google accepts base32hex (0-9, a-v) event IDs; hex digits are a subset. The environment is part
  # of the input because development and production may share Victor's calendar while their
  # booking IDs overlap.
  def event_id_for(booking)
    Digest::SHA256.hexdigest("my-linktree:#{Rails.env}:booking:#{booking.id}")
  end

  def event_body(booking, event_id)
    zone = ActiveSupport::TimeZone[@availability_config[:timezone]]
    starts_at = booking.slot_start.in_time_zone(zone)
    ends_at = starts_at + @availability_config[:slot_duration_minutes].minutes

    {
      id: event_id,
      summary: title(booking),
      description: DESCRIPTION,
      start: { dateTime: starts_at.iso8601, timeZone: zone.tzinfo.name },
      end: { dateTime: ends_at.iso8601, timeZone: zone.tzinfo.name },
      attendees: [ { email: booking.email, displayName: booking.name } ],
      conferenceData: { createRequest: { requestId: event_id, conferenceSolutionKey: { type: "hangoutsMeet" } } }
    }
  end

  def title(booking)
    names = "#{SeoConfig::AUTHOR_NAME} × #{booking.name}"
    booking.company.present? ? "#{names} (#{booking.company})" : names
  end
end
