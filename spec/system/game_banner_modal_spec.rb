require "rails_helper"

RSpec.describe "Game banner", type: :system do
  it "opens the details modal from the top bar and closes it" do
    visit root_path(locale: "en")

    expect(page).to have_css("[aria-controls='game-modal']")
    expect(page).not_to have_css("#game-modal[open]")

    find("[aria-controls='game-modal']").click

    expect(page).to have_css("#game-modal[open]")
    expect(page).to have_css("#game-modal-title", text: "Play Ashen Vault")
    expect(page).to have_link("Download & play", href: SeoConfig::ASHEN_VAULT_RELEASE_URL)

    find("#game-modal button[aria-label='Close']").click

    expect(page).not_to have_css("#game-modal[open]")
  end
end
