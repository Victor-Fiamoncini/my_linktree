# Google's installed-app OAuth flow, run once per environment by `bin/rails google:authorize`
# to mint the refresh token GoogleCalendarClient acts with (ADR 0002).
#
# The redirect goes to http://localhost, where nothing listens: the browser shows a connection
# error, and the `code` Victor needs is in its address bar.
class GoogleOauthClient
  AUTHORIZATION_ENDPOINT = "https://accounts.google.com/o/oauth2/v2/auth"
  REDIRECT_URI = "http://localhost"
  SCOPES = %w[
    https://www.googleapis.com/auth/calendar.events
    https://www.googleapis.com/auth/calendar.freebusy
  ].freeze

  class Error < StandardError; end

  NETWORK_ERRORS = [ Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError, EOFError ].freeze
  private_constant :NETWORK_ERRORS

  def initialize(credentials: Rails.application.credentials.google)
    @credentials = credentials.to_h
  end

  def configured?
    @credentials[:client_id].present? && @credentials[:client_secret].present?
  end

  # `access_type=offline` gets a refresh token at all; `prompt=consent` gets a new one even when
  # Victor already granted these permissions, since Google only sends it on a consent.
  def consent_url
    query = URI.encode_www_form(
      client_id: @credentials[:client_id], redirect_uri: REDIRECT_URI, response_type: "code",
      scope: SCOPES.join(" "), access_type: "offline", prompt: "consent"
    )

    "#{AUTHORIZATION_ENDPOINT}?#{query}"
  end

  # Takes the bare code, or the whole URL from the browser's address bar.
  def refresh_token_for(code_or_redirect_url)
    body = exchange(
      grant_type: "authorization_code", code: code_from(code_or_redirect_url), client_id: @credentials[:client_id],
      client_secret: @credentials[:client_secret], redirect_uri: REDIRECT_URI
    )

    body["refresh_token"].presence || raise(Error, "Google granted access but sent no refresh token: run the task again")
  end

  private

  def code_from(code_or_redirect_url)
    pasted = code_or_redirect_url.strip
    query = pasted[/[?&]code=.*\z/] or return pasted

    URI.decode_www_form(query.delete_prefix("?").delete_prefix("&")).to_h.fetch("code")
  end

  def exchange(form)
    uri = GoogleCalendarClient::TOKEN_ENDPOINT
    request = Net::HTTP::Post.new(uri)
    request.set_form_data(form)

    response = begin
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) { |http| http.request(request) }
    rescue *NETWORK_ERRORS => error
      raise Error, "Google token exchange failed: #{error.class}"
    end
    body = parse(response.body)
    return body if response.is_a?(Net::HTTPSuccess)

    reason = body["error"] && ": #{body["error"]} (#{body["error_description"]})"
    raise Error, "Google token exchange failed with HTTP #{response.code}#{reason}"
  end

  def parse(json)
    JSON.parse(json)
  rescue JSON::ParserError
    {}
  end
end
