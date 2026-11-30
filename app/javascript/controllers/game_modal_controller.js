import { Controller } from "@hotwired/stimulus"

// Opens a custom <dialog>; native showModal() handles focus trapping + Esc.
export default class extends Controller {
  static targets = ["dialog"]

  open(event) {
    event.preventDefault()

    const dialog = this.dialogTarget
    if (typeof dialog.showModal === "function") {
      dialog.showModal()
    } else {
      dialog.setAttribute("open", "")
    }
  }

  close() {
    const dialog = this.dialogTarget
    if (typeof dialog.close === "function") {
      dialog.close()
    } else {
      dialog.removeAttribute("open")
    }
  }

  // Backdrop clicks land on the dialog itself, not its contents
  closeOnBackdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }
}
