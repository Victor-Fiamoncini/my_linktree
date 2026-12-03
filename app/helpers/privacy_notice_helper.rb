module PrivacyNoticeHelper
  # Decided on the server so a returning visitor never sees the notice flash. It shows until the
  # `privacy_notice` cookie (set by privacy_notice_controller.js) holds the current policy version,
  # so bumping PrivacyPolicy::VERSION shows it again. Never on the Privacy policy page itself.
  def show_privacy_notice?
    controller_name != "privacy_policy" && cookies[:privacy_notice] != PrivacyPolicy::VERSION
  end
end
