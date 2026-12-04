# Acts as Victor on his Google Calendar through the OAuth refresh token in the `google`
# credentials (ADR 0002): swaps it for an access token, then calls the Calendar API.
class GoogleCalendarClient
  TOKEN_ENDPOINT = URI("https://oauth2.googleapis.com/token")
  API_BASE = "https://www.googleapis.com/calendar/v3"
  REQUIRED_KEYS = %i[client_id client_secret refresh_token calendar_id send_updates].freeze

  class Error < StandardError
    attr_reader :status

    def initialize(message, status:)
      super(message)
      @status = status
    end
  end

  # Worth retrying: a 5xx, a 429, or no answer at all (`status` is then nil).
  class TransientError < Error; end

  NETWORK_ERRORS = [ Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError, EOFError ].freeze
  private_constant :NETWORK_ERRORS

  def initialize(credentials: Rails.application.credentials.google)
    @credentials = credentials.to_h
  end

  def configured?
    REQUIRED_KEYS.all? { |key| @credentials[key].present? }
  end

  # Inserts the event with an automatic Meet link; Google emails attendees per `send_updates`.
  # Returns the parsed event.
  def insert_event(event)
    uri = URI("#{events_url}?#{URI.encode_www_form(conferenceDataVersion: 1, sendUpdates: @credentials[:send_updates])}")
    request = Net::HTTP::Post.new(uri, "Content-Type" => "application/json", "Authorization" => "Bearer #{access_token}")
    request.body = event.to_json

    perform(uri, request, "Calendar event insert")
  end

  def get_event(event_id)
    uri = URI("#{events_url}/#{ERB::Util.url_encode(event_id)}")

    perform(uri, Net::HTTP::Get.new(uri, "Authorization" => "Bearer #{access_token}"), "Calendar event fetch")
  end

  private

  def events_url
    "#{API_BASE}/calendars/#{ERB::Util.url_encode(@credentials[:calendar_id])}/events"
  end

  def access_token
    @access_token ||= begin
      request = Net::HTTP::Post.new(TOKEN_ENDPOINT)
      request.set_form_data(grant_type: "refresh_token", client_id: @credentials[:client_id],
                            client_secret: @credentials[:client_secret], refresh_token: @credentials[:refresh_token])

      perform(TOKEN_ENDPOINT, request, "Google token exchange").fetch("access_token")
    end
  end

  def perform(uri, request, label)
    response = begin
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) { |http| http.request(request) }
    rescue *NETWORK_ERRORS => error
      raise TransientError.new("#{label} failed: #{error.class}", status: nil)
    end
    return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)

    status = response.code.to_i
    error_class = status >= 500 || status == 429 ? TransientError : Error
    raise error_class.new("#{label} failed with HTTP #{status}", status:)
  end
end
