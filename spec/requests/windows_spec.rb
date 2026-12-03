require "rails_helper"

RSpec.describe "Windows", type: :request do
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

  describe "on the home page" do
    let(:page) { Nokogiri::HTML(response.body) }

    before { get "/en" }

    it "frames the job match section as a Window" do
      classes = page.at_css("#job-match > div")["class"].split

      expect(classes).to include("px-panel")
      expect(classes).not_to include("px-raised")
    end

    it "gives every Dialog box the same outline, with no per-box line color" do
      dialogs = page.css(".px-dialog")

      # The pull quote, the job match result and the Privacy notice
      expect(dialogs.size).to eq(3)
      expect(dialogs.map { |dialog| dialog["class"] }).to all(satisfy { |classes| !classes.include?("--px-line") })
    end
  end
end
