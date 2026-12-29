// Lets a user paste an image from the clipboard onto an ImageUploadLive
// mount point, in addition to the file picker and drag-and-drop that
// live_file_input/allow_upload already provide. Finds the hidden file
// input LiveView renders for its upload config and feeds it a synthetic
// FileList via DataTransfer, which triggers the same "change" handling a
// real file-picker selection would.
//
// The listener is attached to this.el (made focusable via tabindex), not
// document: a page can have several of these mounted at once (e.g. the
// blog edit page's favicon/hero/theme widgets), and a paste event fires in
// every mounted hook's handler. Listening on this.el means the browser
// only dispatches it to the one that currently has focus -- the same way
// phx-drop-target already scopes drag-and-drop to a single widget -- so a
// paste no longer lands in every widget on the page at once.
const ImagePaste = {
  mounted() {
    this.handlePaste = event => {
      let items = event.clipboardData && event.clipboardData.items
      if (!items) return

      let imageItem = Array.from(items).find(item => item.type.startsWith("image/"))
      if (!imageItem) return

      let file = imageItem.getAsFile()
      if (!file) return

      let input = this.el.querySelector("input[type='file']")
      if (!input) return

      let dataTransfer = new DataTransfer()
      dataTransfer.items.add(file)
      input.files = dataTransfer.files
      input.dispatchEvent(new Event("input", { bubbles: true }))
    }

    this.el.addEventListener("paste", this.handlePaste)
  },

  destroyed() {
    this.el.removeEventListener("paste", this.handlePaste)
  }
}

export default ImagePaste
