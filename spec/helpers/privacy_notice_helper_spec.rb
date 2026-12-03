require "rails_helper"

RSpec.describe PrivacyNoticeHelper, type: :helper do
  describe "#show_privacy_notice?" do
    it "is true with no cookie" do
      expect(helper.show_privacy_notice?).to be(true)
    end

    it "is true when the cookie holds another policy version" do
      helper.request.cookies[:privacy_notice] = "2000-01-01"

      expect(helper.show_privacy_notice?).to be(true)
    end

    it "is false once the cookie holds the current policy version" do
      helper.request.cookies[:privacy_notice] = PrivacyPolicy::VERSION

      expect(helper.show_privacy_notice?).to be(false)
    end

    it "is false on the Privacy policy page, whatever the cookie" do
      allow(helper).to receive(:controller_name).and_return("privacy_policy")

      expect(helper.show_privacy_notice?).to be(false)
    end
  end
end
