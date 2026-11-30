require "rails_helper"

RSpec.describe "Terminal windows", type: :request do
  let(:bars) { Nokogiri::HTML(response.body).css("[data-terminal-bar]") }

  def titles = bars.map { |bar| bar.at_css("[data-terminal-title]").text.strip }

  it "gives every terminal window on the home page a title bar with three traffic lights" do
    get "/en"

    tool_bars = Array.new(Api::McpController::TOOLS.size, "/api/mcp")
    expect(titles).to eq([ "MY_MCP_ENDPOINT.md", *tool_bars, "AGENTS.md" ])
    expect(bars.map { |bar| bar.css("[data-traffic-light]").size }.uniq).to eq([ 3 ])
  end

  it "gives the telemetry terminal window three traffic lights" do
    get "/en/telemetry"

    expect(titles).to eq([ "agents.log" ])
    expect(bars.first.css("[data-traffic-light]").size).to eq(3)
  end
end
