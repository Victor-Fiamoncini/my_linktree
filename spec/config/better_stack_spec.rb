require "rails_helper"

# Production's log drain sends the source token and visitors' request logs to Better Stack, so the
# server has to prove who it is. logtail up to 0.1.23 never checked its certificate, and nothing
# else would notice a gem update going back to that. `build_http` is private because the gem offers
# no public way to ask.
RSpec.describe "The Better Stack connection" do
  subject(:connection) do
    Logtail::LogDevices::HTTP
      .new("dummy-token", ingesting_host: "s1.us-west-2.betterstackdata.com", flush_continuously: false)
      .send(:build_http)
  end

  it "uses TLS" do
    expect(connection).to be_use_ssl
  end

  it "verifies the server's certificate" do
    expect(connection.verify_mode).to eq(OpenSSL::SSL::VERIFY_PEER)
  end
end
