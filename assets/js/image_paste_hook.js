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

    // A hook only mounts once its LiveView is actually connected, so this
    // is a reliable "ready to upload" signal -- unlike the generic
    // `.phx-connected` class, which PhoenixTest.Playwright's assert_has
    // always requires to be on a *visible* element, something the
    // post_embed mount's sr-only root never is (see ImageUploadLive's
    // post_embed render clause). Marked on <body>, not this.el, so a
    // feature test can wait on it regardless of this widget's own
    // visibility.
    if (this.el.hasAttribute("data-post-embed-upload")) {
      document.body.setAttribute("data-post-embed-upload-ready", "true")
    }

    // Relays ImageUploadLive's server-pushed "image-ready" event (fired
    // once an upload finishes) into a plain DOM CustomEvent, so vanilla-JS
    // code elsewhere on the page (e.g. tiptap_editor.js, a separate
    // LiveView process from this one) can react to it without needing its
    // own phx-hook.
    this.handleEvent("image-ready", ({url, alt}) => {
      this.el.dispatchEvent(new CustomEvent("image-ready", { detail: { url, alt }, bubbles: true }))
    })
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

    if (this.el.hasAttribute("data-post-embed-upload")) {
      document.body.removeAttribute("data-post-embed-upload-ready")
    }
  }
}

export default ImagePaste
