import { Editor, StarterKit, ImagePlus } from "../vendor/tiptap"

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

// Only used when the mount element opts in via data-tiptap-image-upload --
// see mountEditor. Finds the hidden file input ImageUploadLive renders for
// a headless `post_embed` mount (see that module's render/1) so the
// toolbar button, and direct paste/drop onto the editor, can all feed it
// the same way a real file-picker selection would.
function postEmbedFileInput() {
  return document.querySelector("[data-post-embed-upload] input[type='file']")
}

function feedImageUpload(file) {
  const input = postEmbedFileInput()
  if (!input) return

  const dataTransfer = new DataTransfer()
  dataTransfer.items.add(file)
  input.files = dataTransfer.files
  input.dispatchEvent(new Event("input", { bubbles: true }))
}

function imageFileFrom(dataTransfer) {
  if (!dataTransfer) return null

  const item = Array.from(dataTransfer.items || []).find(
    item => item.kind === "file" && item.type.startsWith("image/")
  )

  return item ? item.getAsFile() : null
}

function insertImageToolbarGroup() {
  return [
    {
      label: "Insert image",
      icon: "hero-photo",
      command: () => { const input = postEmbedFileInput(); if (input) input.click() }
    }
  ]
}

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

// A one-off, not one of TOOLBAR_GROUPS's plain buttons: editing alt text
// needs a text input, not just a command to run. The button is disabled
// except when the selection is on an imagePlus node (ImagePlus's node
// name -- see assets/vendor/tiptap.js's header comment); clicking it
// reveals the input, pre-filled with that node's current alt text. Enter
// or blurring away commits it via updateAttributes; Escape discards the
// edit instead of committing it on the blur that follows.
function buildAltTextEditor(editor) {
  const wrapper = document.createElement("div")
  wrapper.className = "join"

  const button = document.createElement("button")
  button.type = "button"
  button.className = "btn btn-sm btn-ghost join-item"
  button.title = "Edit alt text"
  button.setAttribute("aria-label", "Edit alt text")

  const iconEl = document.createElement("span")
  iconEl.className = "hero-tag size-4"
  iconEl.setAttribute("aria-hidden", "true")
  button.appendChild(iconEl)

  const input = document.createElement("input")
  input.type = "text"
  input.placeholder = "Alt text"
  input.className = "input input-sm join-item hidden"
  input.setAttribute("aria-label", "Image alt text")

  let skipNextBlurCommit = false

  const commit = () => {
    editor.chain().focus().updateAttributes("imagePlus", {alt: input.value}).run()
    input.classList.add("hidden")
  }

  input.addEventListener("keydown", event => {
    if (event.key === "Enter") {
      event.preventDefault()
      commit()
    } else if (event.key === "Escape") {
      event.preventDefault()
      skipNextBlurCommit = true
      input.classList.add("hidden")
      editor.commands.focus()
    }
  })

  input.addEventListener("blur", () => {
    if (skipNextBlurCommit) {
      skipNextBlurCommit = false
      return
    }
    commit()
  })

  button.addEventListener("click", () => {
    if (!editor.isActive("imagePlus")) return
    input.value = editor.getAttributes("imagePlus").alt || ""
    input.classList.remove("hidden")
    input.focus()
  })

  editor.on("transaction", () => {
    const active = editor.isActive("imagePlus")
    button.disabled = !active
    if (!active) input.classList.add("hidden")
  })

  wrapper.appendChild(button)
  wrapper.appendChild(input)
  return wrapper
}

function buildToolbar(editor, groups) {
  const toolbar = document.createElement("div")
  toolbar.className = "flex flex-wrap gap-2 bg-base-200 rounded-box p-2 mb-2"

  groups.forEach(actions => {
    const group = document.createElement("div")
    group.className = "join"

    actions.forEach(action => group.appendChild(buildToolbarButton(action, editor)))

    toolbar.appendChild(group)
  })

  return toolbar
}

export function mountEditor(mountEl) {
  const imageUpload = mountEl.dataset.tiptapImageUpload === "true"
  const hiddenInput = document.querySelector(mountEl.dataset.tiptapTarget)
  const content = document.createElement("div")
  mountEl.appendChild(content)

  const editor = new Editor({
    element: content,
    extensions: [StarterKit, ImagePlus],
    content: hiddenInput.value,
    editorProps: {
      attributes: {
        class: "prose max-w-none dark:prose-invert whitespace-pre-wrap border border-base-300 rounded-box p-3 min-h-48 focus:outline-none"
      },
      handlePaste: !imageUpload ? undefined : (_view, event) => {
        const file = imageFileFrom(event.clipboardData)
        if (!file) return false
        event.preventDefault()
        feedImageUpload(file)
        return true
      },
      handleDrop: !imageUpload ? undefined : (_view, event) => {
        const file = imageFileFrom(event.dataTransfer)
        if (!file) return false
        event.preventDefault()
        feedImageUpload(file)
        return true
      }
    },
    onUpdate: ({editor}) => { hiddenInput.value = editor.getHTML() }
  })

  const groups = imageUpload ? [...TOOLBAR_GROUPS, insertImageToolbarGroup()] : TOOLBAR_GROUPS
  const toolbar = buildToolbar(editor, groups)
  toolbar.appendChild(buildAltTextEditor(editor))
  mountEl.insertBefore(toolbar, content)

  if (imageUpload) {
    const uploadContainer = document.querySelector("[data-post-embed-upload]")
    uploadContainer?.addEventListener("image-ready", ({detail: {url, alt}}) => {
      editor.chain().focus().setImage({src: url, alt: alt || ""}).run()
    })
  }

  const form = mountEl.closest("form")
  if (form) {
    form.addEventListener("submit", () => { hiddenInput.value = editor.getHTML() })
  }

  return {editor, hiddenInput, form}
}

export function mountAllEditors() {
  return Array.from(document.querySelectorAll("[data-tiptap-editor]")).map(mountEditor)
}
