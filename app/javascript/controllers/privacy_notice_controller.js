import { Controller } from "@hotwired/stimulus"
import { setPreferenceCookie } from "controllers/cookie"

// Dismisses the Privacy notice: stores the policy version it was shown for, the way
// theme_controller.js stores the theme, so the server leaves it out until the version changes.
export default class extends Controller {
  static values = { version: String }

  dismiss() {
    setPreferenceCookie("privacy_notice", this.versionValue)

    this.element.remove()
  }
}
