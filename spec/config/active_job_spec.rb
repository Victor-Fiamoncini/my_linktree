require "rails_helper"

# Active Job logs each job's arguments by default, and a mail job's are the raw form fields. The
# Privacy policy promises those never reach the request logs.
RSpec.describe "Job logging" do
  let(:output) { StringIO.new }

  around do |example|
    original = ActiveJob::Base.logger
    ActiveJob::Base.logger = ActiveSupport::Logger.new(output, level: :info)
    example.run
  ensure
    ActiveJob::Base.logger = original
  end

  it "keeps a contact message and its sender out of the log" do
    SendContactEmailUseCase.new.execute(name: "Ada Lovelace", email: "ada@example.com", message: "a private message")

    expect(output.string).to include("ActionMailer::MailDeliveryJob")
    expect(output.string).not_to match(/Ada Lovelace|ada@example\.com|a private message/)
  end

  it "keeps a hire request and its contact out of the log" do
    SendHireRequestUseCase.new.execute(name: "Ada Lovelace", contact: "ada@example.com", brief: "a private brief")

    expect(output.string).to include("ActionMailer::MailDeliveryJob")
    expect(output.string).not_to match(/Ada Lovelace|ada@example\.com|a private brief/)
  end
end
