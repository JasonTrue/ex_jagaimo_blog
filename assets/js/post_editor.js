import { mountAllEditors } from "./tiptap_editor"

// Warns before the user loses in-progress edits to a post: a native
// "leave site?" prompt for an actual tab close/refresh/address-bar
// navigation (browsers don't allow a custom message or buttons there),
// plus a real Save/Revert/Continue modal for any same-page link click,
// since that case we can actually intercept and control.
function setupUnsavedChangesGuard(form, editor, hiddenStoryInput) {
  const titleInput = form.querySelector("#post_title")
  const tagsInput = form.querySelector("#post_tags")
  const modal = document.getElementById("unsaved-changes-modal")
  if (!titleInput || !tagsInput || !modal) return

  const initial = {
    title: titleInput.value,
    tags: tagsInput.value,
    story: hiddenStoryInput.value
  }

  let saving = false
  let pendingHref = null

  function isDirty() {
    return titleInput.value !== initial.title ||
      tagsInput.value !== initial.tags ||
      hiddenStoryInput.value !== initial.story
  }

  form.addEventListener("submit", () => { saving = true })

  window.addEventListener("beforeunload", event => {
    if (saving || !isDirty()) return
    event.preventDefault()
    event.returnValue = ""
  })

  // Capture phase, plus stopPropagation below: app.js's `phoenix_html` import
  // attaches its own (bubble-phase) click listener to `document` to turn
  // data-method links (e.g. "Log out") into form submissions, and it
  // doesn't know about this modal. Intercepting during capture guarantees
  // we run first and can stop that listener from ever seeing the click,
  // regardless of script load order.
  document.addEventListener("click", event => {
    if (saving) return

    const link = event.target.closest("a[href]")
    if (!link || link.target === "_blank") return
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
    if (!isDirty()) return

    event.preventDefault()
    event.stopPropagation()
    pendingHref = link.href
    modal.showModal()
  }, true)

  document.getElementById("unsaved-changes-continue").addEventListener("click", () => {
    pendingHref = null
    modal.close()
  })

  document.getElementById("unsaved-changes-revert").addEventListener("click", () => {
    titleInput.value = initial.title
    tagsInput.value = initial.tags
    editor.commands.setContent(initial.story)
    hiddenStoryInput.value = initial.story
    modal.close()
    if (pendingHref) window.location.href = pendingHref
  })

  document.getElementById("unsaved-changes-save").addEventListener("click", () => {
    saving = true
    modal.close()
    form.requestSubmit()
  })
}

// Bridges ImageUploadLive's "Insert into post" button (a plain DOM button
// with data attributes, not phx-click -- insertion is a pure client-side
// action with no server round-trip, and ImageUploadLive is a separate
// LiveView process from this vanilla-JS editor, so they can't call each
// other's functions directly) into the Story editor's content.
function setupImageInsertion(editor) {
  document.addEventListener("click", event => {
    const button = event.target.closest("[data-insert-image]")
    if (!button) return

    editor.chain().focus().setImage({
      src: button.dataset.imageUrl,
      alt: button.dataset.imageAlt || ""
    }).run()
  })
}

const editors = mountAllEditors()

editors.forEach(({editor, hiddenInput, form}) => {
  if (form) setupUnsavedChangesGuard(form, editor, hiddenInput)
})

if (editors.length > 0) setupImageInsertion(editors[0].editor)
