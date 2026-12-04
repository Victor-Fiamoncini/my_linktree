class AddCalendarEventToBookings < ActiveRecord::Migration[8.1]
  def change
    add_column :bookings, :google_event_id, :string
    add_column :bookings, :meet_url, :string
  end
end
