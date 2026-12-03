require "rails_helper"
require "fugit"

# config/recurring.yml is only read when the production `job` role boots, so a bad class name or
# schedule would otherwise surface there first. Mirrors SolidQueue::RecurringTask's own check (a
# Fugit::Cron, parsed with multi: :fail), which can't run here: it needs queue tables the test
# database doesn't have. Plain Fugit.parse is too lenient: it reads "evry day at 4am" as a time.
RSpec.describe "config/recurring.yml" do
  tasks = Rails.application.config_for(:recurring, env: "production")

  it "schedules at least one task in production" do
    expect(tasks).not_to be_empty
  end

  tasks.each do |key, task|
    describe key.to_s do
      it "has a schedule Solid Queue can parse" do
        expect(Fugit.parse(task[:schedule], multi: :fail)).to be_a(Fugit::Cron)
      end

      it "names a job class that exists, or runs a command" do
        if task[:class]
          expect(task[:class].safe_constantize).to be < ActiveJob::Base
        else
          expect(task[:command]).to be_present
        end
      end
    end
  end
end
