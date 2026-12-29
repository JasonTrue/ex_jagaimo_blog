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
// Warns before the user loses an in-progress upload or an alt text edit
// that hasn't autosaved yet (see ImageUploadLive's data-dirty attribute),
// the same native "leave site?" prompt post_editor.js uses for the post
// edit/new pages. A page can have several of these widgets mounted at once
// (e.g. the blog edit page's favicon/hero widgets), each its own LiveView,
// so dirty state is tracked per-widget-id in a page-level registry and the
// single page-level listener (bound once, lazily) warns if any are dirty.
window.__dirtyImageUploads = window.__dirtyImageUploads || new Set()

if (!window.__imageUploadBeforeUnloadBound) {
  window.__imageUploadBeforeUnloadBound = true
  window.addEventListener("beforeunload", event => {
    if (window.__dirtyImageUploads.size === 0) return
    event.preventDefault()
    event.returnValue = ""
  })
}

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
    this.updateDirtyState()
  },

  updated() {
    this.updateDirtyState()
  },

  updateDirtyState() {
    if (this.el.dataset.dirty === "true") {
      window.__dirtyImageUploads.add(this.el.id)
    } else {
      window.__dirtyImageUploads.delete(this.el.id)
    }
  },

  destroyed() {
    this.el.removeEventListener("paste", this.handlePaste)
    window.__dirtyImageUploads.delete(this.el.id)
  }
}

export default ImagePaste
