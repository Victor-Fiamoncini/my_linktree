namespace :google do
  desc "Authorize this environment on Google Calendar and print the refresh token to store (docs/credentials.md)"
  task authorize: :environment do
    client = GoogleOauthClient.new
    unless client.configured?
      abort "Set google.client_id and google.client_secret first: bin/rails credentials:edit --environment #{Rails.env}"
    end

    puts "1. Open this URL, signed in as the Google account that owns the calendar, and allow access:"
    puts
    puts client.consent_url
    puts
    puts "2. Google then sends the browser to #{GoogleOauthClient::REDIRECT_URI}, which fails to load: that's expected."
    print "   Paste the URL from the address bar (or just its code) here: "

    refresh_token = client.refresh_token_for($stdin.gets.to_s)

    puts
    puts "3. Store this under `google` with bin/rails credentials:edit --environment #{Rails.env}:"
    puts
    puts "   refresh_token: #{refresh_token}"
  rescue GoogleOauthClient::Error => error
    abort error.message
  end
end
