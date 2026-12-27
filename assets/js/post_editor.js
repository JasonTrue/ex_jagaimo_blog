import { Editor, StarterKit } from "../vendor/tiptap"

const TOOLBAR_GROUPS = [
  [
    {label: "Bold", icon: "hero-bold", command: editor => editor.chain().focus().toggleBold().run(), isActive: editor => editor.isActive("bold")},
    {label: "Italic", icon: "hero-italic", command: editor => editor.chain().focus().toggleItalic().run(), isActive: editor => editor.isActive("italic")}
  ],
  [
    {label: "Heading 2", icon: "hero-h2", command: editor => editor.chain().focus().toggleHeading({level: 2}).run(), isActive: editor => editor.isActive("heading", {level: 2})},
    {label: "Heading 3", icon: "hero-h3", command: editor => editor.chain().focus().toggleHeading({level: 3}).run(), isActive: editor => editor.isActive("heading", {level: 3})}
  ],
  [
    {label: "Bullet list", icon: "hero-list-bullet", command: editor => editor.chain().focus().toggleBulletList().run(), isActive: editor => editor.isActive("bulletList")},
    {label: "Numbered list", icon: "hero-numbered-list", command: editor => editor.chain().focus().toggleOrderedList().run(), isActive: editor => editor.isActive("orderedList")},
    {label: "Quote", icon: "hero-chat-bubble-left-right", command: editor => editor.chain().focus().toggleBlockquote().run(), isActive: editor => editor.isActive("blockquote")}
  ],
  [
    {label: "Undo", icon: "hero-arrow-uturn-left", command: editor => editor.chain().focus().undo().run()},
    {label: "Redo", icon: "hero-arrow-uturn-right", command: editor => editor.chain().focus().redo().run()}
  ]
]

function buildToolbarButton({label, icon, command, isActive}, editor) {
  const button = document.createElement("button")
  button.type = "button"
  button.className = "btn btn-sm btn-ghost join-item"
  button.title = label
  button.setAttribute("aria-label", label)

  const iconEl = document.createElement("span")
  iconEl.className = `${icon} size-4`
  iconEl.setAttribute("aria-hidden", "true")
  button.appendChild(iconEl)

  button.addEventListener("click", () => command(editor))

  if (isActive) {
    editor.on("transaction", () => button.classList.toggle("btn-active", isActive(editor)))
  }

  return button
}

function buildToolbar(editor) {
  const toolbar = document.createElement("div")
  toolbar.className = "flex flex-wrap gap-2 bg-base-200 rounded-box p-2 mb-2"

  TOOLBAR_GROUPS.forEach(actions => {
    const group = document.createElement("div")
    group.className = "join"

    actions.forEach(action => group.appendChild(buildToolbarButton(action, editor)))

    toolbar.appendChild(group)
  })

  return toolbar
}

function mountEditor(mountEl) {
  const hiddenInput = document.querySelector(mountEl.dataset.tiptapTarget)
  const content = document.createElement("div")
  mountEl.appendChild(content)

  const editor = new Editor({
    element: content,
    extensions: [StarterKit],
    content: hiddenInput.value,
    editorProps: {
      attributes: {
        class: "prose max-w-none dark:prose-invert whitespace-pre-wrap border border-base-300 rounded-box p-3 min-h-48 focus:outline-none"
      }
    },
    onUpdate: ({editor}) => { hiddenInput.value = editor.getHTML() }
  })

  mountEl.insertBefore(buildToolbar(editor), content)

  const form = mountEl.closest("form")
  if (form) {
    form.addEventListener("submit", () => { hiddenInput.value = editor.getHTML() })
    setupUnsavedChangesGuard(form, editor, hiddenInput)
  }
}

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

document.querySelectorAll("[data-tiptap-editor]").forEach(mountEditor)
