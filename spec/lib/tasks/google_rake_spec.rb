require "rails_helper"
require "rake"

RSpec.describe "google:authorize" do
  subject(:task) { Rake::Task["google:authorize"] }

  before(:context) { Rails.application.load_tasks unless Rake::Task.task_defined?("google:authorize") }

  after { task.reenable }

  it "prints the consent URL, then swaps the pasted code for a refresh token to store" do
    stub_google_credentials
    stub_request(:post, GoogleCalendarClient::TOKEN_ENDPOINT.to_s)
      .with(body: hash_including(grant_type: "authorization_code", code: "4/0Ab-code"))
      .to_return(body: { access_token: "access-token", refresh_token: "1//refresh-token" }.to_json)
    allow($stdin).to receive(:gets).and_return("4/0Ab-code\n")

    expect { task.invoke }.to output(
      a_string_including(
        "https://accounts.google.com/o/oauth2/v2/auth?client_id=client-id",
        "refresh_token: 1//refresh-token",
        "--environment test"
      )
    ).to_stdout
  end

  it "stops with Google's reason when it rejects the pasted code" do
    stub_google_credentials
    stub_request(:post, GoogleCalendarClient::TOKEN_ENDPOINT.to_s)
      .to_return(status: 400, body: { error: "invalid_grant", error_description: "Bad Request" }.to_json)
    allow($stdin).to receive(:gets).and_return("4/0Ab-code\n")

    expect { task.invoke }.to raise_error(SystemExit)
      .and output(/invalid_grant \(Bad Request\)/).to_stderr
      .and output(/accounts\.google\.com/).to_stdout
  end

  it "stops before Google when the environment has no client ID and secret" do
    expect { task.invoke }.to raise_error(SystemExit).and output(/google\.client_id and google\.client_secret/).to_stderr
  end
end
