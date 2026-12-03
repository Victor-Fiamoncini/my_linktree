import { Controller } from "@hotwired/stimulus"

const COOKIE_MAX_AGE = 60 * 60 * 24 * 365

// Dismisses the Privacy notice: stores the policy version it was shown for, the way
// theme_controller.js stores the theme, so the server leaves it out until the version changes.
export default class extends Controller {
  static values = { version: String }

  dismiss() {
    document.cookie = `privacy_notice=${encodeURIComponent(this.versionValue)}; path=/; max-age=${COOKIE_MAX_AGE}; samesite=lax`

    this.element.remove()
  }
}
