// Lets a user paste an image from the clipboard onto an ImageUploadLive
// mount point, in addition to the file picker and drag-and-drop that
// live_file_input/allow_upload already provide. Finds the hidden file
// input LiveView renders for its upload config and feeds it a synthetic
// FileList via DataTransfer, which triggers the same "change" handling a
// real file-picker selection would.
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

    document.addEventListener("paste", this.handlePaste)
  },

  destroyed() {
    document.removeEventListener("paste", this.handlePaste)
  }
}

export default ImagePaste
