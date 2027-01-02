import { mountAllEditors } from "./tiptap_editor"

// Warns before the user loses in-progress edits to a post: a native
// "leave site?" prompt for an actual tab close/refresh/address-bar
// navigation (browsers don't allow a custom message or buttons there),
// plus a real Save/Revert/Continue modal for any same-page link click,
// since that case we can actually intercept and control.
function setupUnsavedChangesGuard(form, editor, hiddenStoryInput, saveNow) {
  // form.elements, not form.querySelector: TagEditorLive renders the tags
  // input outside the form, tied to it only by its `form` attribute.
  const titleInput = form.elements["post[title]"]
  const summaryInput = form.elements["post[summary]"]
  const tagsInput = form.elements["post[tags]"]
  const modal = document.getElementById("unsaved-changes-modal")
  if (!titleInput || !summaryInput || !tagsInput || !modal) return

  // Only drafts have these.
  const whenInputs = Array.from(form.querySelectorAll("[name='post[when]']"))
  const scheduledAtInput = form.elements["post[scheduled_at]"]
  const chosenTime = () =>
    whenInputs.some(input => input.checked && input.value === "later") ? scheduledAtInput.value : null

  const initial = {
    time: chosenTime(),
    title: titleInput.value,
    summary: summaryInput.value,
    tags: tagsInput.value,
    story: hiddenStoryInput.value
  }

  let saving = false
  let pendingLink = null

  function isDirty() {
    return titleInput.value !== initial.title ||
      summaryInput.value !== initial.summary ||
      tagsInput.value !== initial.tags ||
      chosenTime() !== initial.time ||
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
    pendingLink = link
    modal.showModal()
  }, true)

  document.getElementById("unsaved-changes-continue").addEventListener("click", () => {
    pendingLink = null
    modal.close()
  })

  document.getElementById("unsaved-changes-revert").addEventListener("click", () => {
    titleInput.value = initial.title
    summaryInput.value = initial.summary
    tagsInput.value = initial.tags
    whenInputs.forEach(input => { input.checked = input.defaultChecked })
    if (initial.time !== null) scheduledAtInput.value = initial.time
    editor.commands.setContent(initial.story)
    hiddenStoryInput.value = initial.story
    modal.close()
    // The edits may have been autosaved already, so autosave the original too.
    saveNow().then(() => pendingLink?.click())
  })

  document.getElementById("unsaved-changes-save").addEventListener("click", () => {
    saving = true
    modal.close()
    form.requestSubmit()
  })
}

function setupGeneratedSummary() {
  const button = document.querySelector("[data-use-generated-summary]")
  const text = document.querySelector("[data-generated-summary-text]")
  if (!button || !text) return

  const summaryInput = button.closest("form").elements["post[summary]"]

  button.addEventListener("click", () => {
    summaryInput.value = text.textContent.trim()
    summaryInput.focus()
  })
}

// The tab is opened before saving finishes, because browsers block tabs that
// don't open directly from a click.
function setupPreview(saveNow) {
  document.querySelector("[data-preview-draft]")?.addEventListener("click", event => {
    const tab = window.open("", "draft-preview")
    if (!tab) return
    event.preventDefault()
    saveNow().then(() => { tab.location.href = event.target.href })
  })
}

setupGeneratedSummary()

const editors = mountAllEditors()

editors.forEach(({editor, hiddenInput, form, saveNow}) => {
  if (form) setupUnsavedChangesGuard(form, editor, hiddenInput, saveNow)
  setupPreview(saveNow)
})
