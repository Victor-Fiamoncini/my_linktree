# Google Calendar mirrors Bookings, through an OAuth refresh token

Each **Booking** gets a **Calendar event** on Victor's Google Calendar, with a Google Meet link and an invite sent to the guest. The **Booking** row stays the source of truth: its unique slot index decides whether a slot is taken, and the **Calendar event** is a copy created afterwards by a background job. That way a Google outage never fails a booking, and an agent's request never waits on Google. Victor's calendar lives on a consumer Gmail account, where a service account can neither invite outside guests nor create Meet links (that needs Google Workspace with domain-wide delegation). So the site acts as Victor through a refresh token from a one-time OAuth consent, kept in each environment's encrypted credentials.

## Considered options

- **A service account.** Rejected: it doesn't work on a consumer Gmail calendar.
- **Creating the event inside the booking request.** Rejected: Google's availability would then decide whether a **Booking** could be made.

## Consequences

- A **Booking** can end up without a **Calendar event** once the job's retries run out. The job reports that as `booking.calendar_sync_failed`, and Victor creates the event by hand.
- The event ID is derived from the **Booking**, so a retry can never create a second event or send a second invite.
- The OAuth app must be published as "In production" (unverified is fine). In "Testing", Google expires refresh tokens after 7 days.
- Google keeps its copy of the guest's name and email after the 90-day **Booking** purge, and the **Privacy policy** has to say so.
- Every invite goes out from Victor's personal Google account to whatever address the agent gave. The only protection against abuse is the existing `schedule_meeting` rate limits.
