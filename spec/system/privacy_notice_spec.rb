require "rails_helper"

RSpec.describe "Privacy notice", type: :system do
  let(:notice_selector) { "section[role='region'][aria-labelledby='privacy-notice-heading']" }

  def rect(selector)
    page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector(#{selector.to_json}).getBoundingClientRect(); return { left: r.left, right: r.right, top: r.top, bottom: r.bottom } })()
    JS
  end

  # The notice rises 16px into place (`animate-rise`, 240ms in 4px steps). Measured mid-animation,
  # a slow runner reads it up to 16px low, so let its animations finish before taking a rect. Only
  # the notice's own: the page also runs infinite ones (blink, hop) that never finish. The async
  # script times out at Capybara's wait time, so give a slow runner more than the default 2s.
  def wait_for_animations(selector)
    using_wait_time(10) do
      page.evaluate_async_script(<<~JS)
        const done = arguments[arguments.length - 1];
        const animations = document.querySelector(#{selector.to_json}).getAnimations();
        Promise.all(animations.map((a) => a.finished)).then(() => done(true), () => done(true));
      JS
    end
  end

  it "hides on Got it, stores the current policy version, and stays gone after a reload" do
    visit root_path(locale: "en")

    expect(page).to have_css(notice_selector)

    within(notice_selector) { click_button "Got it" }

    expect(page).to have_no_css(notice_selector)

    # Over plain http (local development) the cookie must still be set, so `secure` is left off:
    # it's only added over https (#71).
    cookie = page.driver.browser.cookies["privacy_notice"]
    expect(cookie.value).to eq(PrivacyPolicy::VERSION)
    expect(cookie).not_to be_secure
    expect(cookie.path).to eq("/")
    expect(cookie.samesite).to eq("Lax")

    visit root_path(locale: "en")

    expect(page).to have_css("footer")
    expect(page).to have_no_css(notice_selector)
  end

  it "is dismissable from the keyboard" do
    visit root_path(locale: "en")

    find("#{notice_selector} button").send_keys(:enter)

    expect(page).to have_no_css(notice_selector)
  end

  it "fits inside a 320px viewport and leaves the end of the page uncovered" do
    page.current_window.resize_to(320, 640)
    visit root_path(locale: "pt-BR")
    expect(page).to have_css(notice_selector)
    wait_for_animations(notice_selector)

    notice = rect(notice_selector)
    expect(notice["left"]).to be >= 0
    expect(notice["right"]).to be <= 320
    expect(notice["bottom"]).to be <= 640

    %w[button a].each do |tag|
      control = rect("#{notice_selector} #{tag}")
      expect(control["left"]).to be >= notice["left"]
      expect(control["right"]).to be <= notice["right"]
    end

    # Scrolled to the end, the notice rests just above the footer: it covers nothing, and the
    # footer stays the last thing on the page, with no empty band below it.
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    footer = rect("footer")
    expect(rect(notice_selector)["bottom"]).to be <= footer["top"]
    expect(footer["bottom"]).to be_within(1).of(page.evaluate_script("window.innerHeight"))
  end
end
