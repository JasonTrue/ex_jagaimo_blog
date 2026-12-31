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

// A floating control anchored to each image's own lower-right corner
// (like tiptap-image-plus's own resize handles and alignment icons, but
// always shown, not just while that image is selected -- so an author
// can see at a glance which images in a long post are still missing alt
// text). The icon itself reflects that image's current alt text: solid
// when it's set, pulsing red-outline when it's missing. Clicking it
// reveals a multiline textarea, pre-filled with that node's current alt
// text; Escape discards the edit, anything else (blurring away, or
// Control/Cmd+Enter) commits it via updateAttributes.
function buildAltTextEditor(editor, content) {
  const overlays = new Map() // imagePlus node's DOM -> {overlay, iconEl, textarea, pos}

  function eachImagePlusNode(fn) {
    editor.state.doc.descendants((node, pos) => {
      if (node.type.name !== "imagePlus") return
      const dom = editor.view.nodeDOM(pos)
      if (dom instanceof HTMLElement) fn(node, pos, dom)
    })
  }

  function buildOverlay() {
    const entry = {pos: null}
    const overlay = document.createElement("div")
    overlay.className = "join absolute z-10"

    const button = document.createElement("button")
    button.type = "button"
    button.className = "btn btn-xs btn-ghost join-item bg-base-100 shadow"
    button.title = "Edit alt text"
    button.setAttribute("aria-label", "Edit alt text")

    const iconEl = document.createElement("span")
    iconEl.setAttribute("aria-hidden", "true")
    button.appendChild(iconEl)

    const textarea = document.createElement("textarea")
    textarea.rows = 2
    textarea.placeholder = "Alt text"
    textarea.className = "textarea textarea-xs join-item hidden"
    textarea.setAttribute("aria-label", "Image alt text")

    let skipNextBlurCommit = false

    const commit = () => {
      editor.chain().focus().updateAttributes("imagePlus", {alt: textarea.value}).run()
      textarea.classList.add("hidden")
    }

    textarea.addEventListener("keydown", event => {
      if (event.key === "Enter" && (event.ctrlKey || event.metaKey)) {
        event.preventDefault()
        commit()
      } else if (event.key === "Escape") {
        event.preventDefault()
        skipNextBlurCommit = true
        textarea.classList.add("hidden")
        editor.commands.focus()
      }
    })

    textarea.addEventListener("blur", () => {
      if (skipNextBlurCommit) {
        skipNextBlurCommit = false
        return
      }
      commit()
    })

    // This overlay lives outside .image-plus-container (it's positioned
    // over the image via CSS, not nested inside it), so without this,
    // ImagePlus's own document-level "click outside the image" listener
    // (see ImageNodeView.setupContentClick) would treat any click here --
    // opening this editor, or just clicking into the textarea to move the
    // cursor -- as deselecting the image, clearing the border its own
    // resize/alignment controls' visibility depends on.
    overlay.addEventListener("click", event => event.stopPropagation())

    button.addEventListener("click", () => {
      const current = editor.state.doc.nodeAt(entry.pos)
      textarea.value = (current && current.attrs.alt) || ""
      textarea.classList.remove("hidden")
      textarea.focus()
    })

    overlay.appendChild(button)
    overlay.appendChild(textarea)
    entry.overlay = overlay
    entry.iconEl = iconEl
    entry.textarea = textarea
    return entry
  }

  function updateIcon(iconEl, alt) {
    const hasAlt = !!(alt && alt.trim() !== "")
    const className = hasAlt ? "hero-tag-solid size-4" : "hero-tag size-4 text-error alt-text-icon-missing"
    // Only reassign when it actually changes -- editor.on("transaction")
    // fires on every edit anywhere in the document, and re-setting the
    // same className restarts the pulse's CSS animation from scratch,
    // which would otherwise make it look like it never gets anywhere.
    if (iconEl.className !== className) iconEl.className = className
  }

  function syncOverlays() {
    const contentRect = content.getBoundingClientRect()
    const seen = new Set()

    eachImagePlusNode((node, pos, dom) => {
      seen.add(dom)

      let entry = overlays.get(dom)
      if (!entry) {
        entry = buildOverlay()
        overlays.set(dom, entry)
        content.appendChild(entry.overlay)
      }
      entry.pos = pos

      updateIcon(entry.iconEl, node.attrs.alt)

      const targetRect = dom.getBoundingClientRect()
      entry.overlay.style.top = `${targetRect.bottom - contentRect.top + 4}px`
      entry.overlay.style.right = `${contentRect.right - targetRect.right}px`
    })

    for (const [dom, entry] of overlays) {
      if (seen.has(dom)) continue
      entry.overlay.remove()
      overlays.delete(dom)
    }
  }

  editor.on("transaction", syncOverlays)
  window.addEventListener("resize", syncOverlays)
  syncOverlays()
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
  content.className = "relative"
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
  mountEl.insertBefore(buildToolbar(editor, groups), content)
  buildAltTextEditor(editor, content)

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
