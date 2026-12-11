require "rails_helper"
require "kamal"

# config/deploy.yml is only read by a deploy, so a log option Docker rejects would otherwise
# surface there first. Checks the arguments Kamal hands to `docker run`.
RSpec.describe "config/deploy.yml" do
  server_ip = "192.0.2.1" # a documentation address, standing in for the real one

  let(:config) { Kamal::Configuration.create_from(config_file: Rails.root.join("config/deploy.yml"), version: "test") }

  around do |example|
    original = ENV.to_h.slice("KAMAL_SERVER_IP", "KAMAL_DESTINATION")
    ENV["KAMAL_SERVER_IP"] = server_ip
    example.run
  ensure
    %w[KAMAL_SERVER_IP KAMAL_DESTINATION].each { |key| ENV[key] = original[key] }
  end

  %w[web job].each do |role|
    it "logs the #{role} containers to journald, with no max-size" do
      args = config.role(role).logging_args.join(" ")

      expect(args).to match(/--log-driver[= ]"?journald/)
      expect(args).not_to include("max-size")
    end
  end

  # Docker refuses to start a journald container that has a max-size.
  it "logs kamal-proxy to journald, with no max-size" do
    args = config.proxy_run(server_ip).docker_options_args.join(" ")

    expect(args).to match(/--log-driver[= ]"?journald/)
    expect(args).not_to include("max-size")
  end
end
