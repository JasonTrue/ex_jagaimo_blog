import { Editor, StarterKit, ImagePlus as BaseImagePlus, Table, TableRow, TableHeader, TableCell } from "../vendor/tiptap"

// tiptap-image-plus's image node is block-level, and ProseMirror's mark
// commands (addMark/setMark, which the "link" mark's setLink/toggleLink
// rely on) only ever apply to *inline* content -- they're no-ops against
// a block node regardless of what the schema's own `marks` option says
// is allowed on it. That made every "click image to see full-size" post
// (an <a href> wrapping an <img>) silently and completely lose that link
// the moment it round-tripped through this editor.
//
// Rather than make images inline (a much bigger change, affecting layout
// for every image on the site, not just linked ones), this models the
// link as the image's own `linkHref` attribute instead of a mark:
// parseHTML prefers a rule that reads the href off a wrapping <a> when
// present, falling back to the plain (inherited) image rule otherwise;
// renderHTML wraps the <img> in that <a> again when linkHref is set.
const ImagePlus = BaseImagePlus.extend({
  addAttributes() {
    return {
      ...this.parent?.(),
      linkHref: {
        default: null,
        // Handled by this extension's own parseHTML rule below (it needs
        // the <img>'s *parent* element, which a plain per-attribute
        // parseHTML callback -- scoped to the matched element itself --
        // can't see), not by this attribute's own.
        parseHTML: () => null,
        // Rendered as part of the wrapping <a> in renderHTML below, not
        // as a plain attribute on the <img> itself.
        renderHTML: () => ({})
      }
    }
  },
  parseHTML() {
    return [
      {
        tag: "a[href] img[src]",
        priority: 1001,
        getAttrs: el => {
          const href = el.parentElement && el.parentElement.getAttribute("href")
          return href ? {linkHref: href} : false
        }
      },
      ...this.parent?.()
    ]
  },
  renderHTML({node, HTMLAttributes}) {
    const img = ["img", HTMLAttributes]
    return node.attrs.linkHref ? ["a", {href: node.attrs.linkHref}, img] : img
  }
})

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
    {label: "Insert table", icon: "hero-table-cells", command: editor => editor.chain().focus().insertTable({rows: 2, cols: 2, withHeaderRow: true}).run()}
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

// Floating controls anchored to each image's own lower-right corner
// (like tiptap-image-plus's own resize handles and alignment icons, but
// always shown, not just while that image is selected -- so an author
// can see at a glance which images in a long post are still missing alt
// text, or linked to a full-size version). Each icon reflects that
// image's current state: alt text solid when set, pulsing red-outline
// when missing; link solid when the image has a `linkHref` (see the
// ImagePlus extension above -- a plain attribute, not a mark, since
// marks can't attach to a block-level node like this one), plain
// outline otherwise. Clicking either reveals its own small panel;
// Escape discards the edit, anything else (blurring away, Save, or for
// alt text Control/Cmd+Enter) commits it via a direct transaction.
function buildAltTextEditor(editor, content) {
  const overlays = new Map() // imagePlus node's DOM -> {overlay, iconEl, textarea, linkIconEl, linkInput, pos}

  // editor.on("transaction") alone misses a resize that isn't caused by an
  // edit or a selection change -- notably the image's own layout settling
  // once it finishes loading, right after insertion, which would otherwise
  // leave the overlay stuck at the position of the pre-load (collapsed)
  // box until something else happens to trigger a transaction (e.g.
  // clicking the image to select it).
  const resizeObserver = new ResizeObserver(() => syncOverlays())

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
    overlay.className = "absolute z-10 flex flex-col items-end gap-1"

    const buttonsRow = document.createElement("div")
    buttonsRow.className = "flex gap-1"

    const button = document.createElement("button")
    button.type = "button"
    button.className = "btn btn-xs btn-ghost bg-base-100 shadow"
    button.title = "Edit alt text"
    button.setAttribute("aria-label", "Edit alt text")

    const iconEl = document.createElement("span")
    iconEl.setAttribute("aria-hidden", "true")
    button.appendChild(iconEl)

    const panel = document.createElement("div")
    panel.className = "card bg-base-100 shadow p-2 gap-2 hidden w-56"

    const textarea = document.createElement("textarea")
    textarea.rows = 2
    textarea.placeholder = "Alt text"
    textarea.className = "textarea textarea-xs w-full"
    textarea.setAttribute("aria-label", "Image alt text")
    // This textarea lives inside the post's own <form> (it's appended
    // into the editor's content div). Chromium and Firefox both submit a
    // textarea's enclosing form on Ctrl/Cmd+Enter as a native shortcut,
    // which would otherwise submit the whole post (mid-edit, before
    // Title is even filled in) the instant our own Ctrl/Cmd+Enter
    // shortcut commits the alt text -- preventDefault() on keydown alone
    // doesn't suppress it. Pointing `form` at a nonexistent id
    // disassociates this element from any form, which also disables that
    // native shortcut for it.
    textarea.setAttribute("form", "tiptap-alt-text-has-no-form")

    const footer = document.createElement("div")
    footer.className = "flex items-center justify-between gap-2"

    const hint = document.createElement("span")
    hint.className = "text-xs opacity-60"
    hint.textContent = "Ctrl/\u2318+Enter to save"

    const saveButton = document.createElement("button")
    saveButton.type = "button"
    saveButton.className = "btn btn-xs btn-primary"
    saveButton.textContent = "Save"

    let skipNextBlurCommit = false
    let committing = false

    const commit = () => {
      if (committing) return
      committing = true
      // Address this image by the position recorded when its overlay was
      // built, via a direct transaction, rather than
      // chain().focus().updateAttributes("imagePlus", ...) (the previous
      // approach): that relied on this image still being ProseMirror's
      // *ambient selection* (not guaranteed -- selection can drift between
      // opening this panel and saving it), and its leading focus() call
      // synchronously fired the textarea's own blur handler before this
      // call's own transaction had finished dispatching, intermittently
      // corrupting the document (see the flaky "post.story =~ <img>"
      // feature test failures). Committing is now a single, focus-free
      // transaction addressed at a specific node, so neither race applies.
      const node = editor.state.doc.nodeAt(entry.pos)
      if (node) {
        editor
          .chain()
          .command(({tr}) => {
            tr.setNodeMarkup(entry.pos, undefined, {...node.attrs, alt: textarea.value})
            return true
          })
          .run()
      }
      panel.classList.add("hidden")
      committing = false
    }

    textarea.addEventListener("keydown", event => {
      if (event.key === "Enter" && (event.ctrlKey || event.metaKey)) {
        event.preventDefault()
        commit()
      } else if (event.key === "Escape") {
        event.preventDefault()
        skipNextBlurCommit = true
        panel.classList.add("hidden")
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

    // mousedown (not click) so this fires before the textarea's blur,
    // keeping skipNextBlurCommit's click-vs-blur distinction meaningful --
    // otherwise blur's own commit would already have run by the time a
    // "click" on this button lands, making it redundant instead of a
    // second, more discoverable way to trigger the same commit.
    saveButton.addEventListener("mousedown", event => {
      event.preventDefault()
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
      panel.classList.remove("hidden")
      textarea.focus()
    })

    // --- image link (linkHref) ---

    const linkButton = document.createElement("button")
    linkButton.type = "button"
    linkButton.className = "btn btn-xs btn-ghost bg-base-100 shadow"
    linkButton.title = "Edit image link"
    linkButton.setAttribute("aria-label", "Edit image link")

    const linkIconEl = document.createElement("span")
    linkIconEl.setAttribute("aria-hidden", "true")
    linkButton.appendChild(linkIconEl)

    const linkPanel = document.createElement("div")
    linkPanel.className = "card bg-base-100 shadow p-2 gap-2 hidden w-64"

    const linkInput = document.createElement("input")
    linkInput.type = "text"
    linkInput.placeholder = "https://example.com"
    linkInput.className = "input input-xs w-full"
    linkInput.setAttribute("aria-label", "Image link URL")
    // Same disassociation trick as the alt-text textarea above -- this
    // input lives inside the post's own <form>, and a plain Enter in a
    // text input submits its enclosing form by default.
    linkInput.setAttribute("form", "tiptap-image-link-has-no-form")

    const linkFooter = document.createElement("div")
    linkFooter.className = "flex items-center justify-end gap-2"

    const removeLinkButton = document.createElement("button")
    removeLinkButton.type = "button"
    removeLinkButton.className = "btn btn-xs btn-ghost"
    removeLinkButton.textContent = "Remove link"
    removeLinkButton.setAttribute("aria-label", "Remove image link")

    const saveLinkButton = document.createElement("button")
    saveLinkButton.type = "button"
    saveLinkButton.className = "btn btn-xs btn-primary"
    saveLinkButton.textContent = "Save"
    saveLinkButton.setAttribute("aria-label", "Save image link")

    let skipNextLinkBlurCommit = false
    let committingLink = false

    const commitLink = () => {
      if (committingLink) return
      committingLink = true
      const node = editor.state.doc.nodeAt(entry.pos)
      if (node) {
        const linkHref = linkInput.value.trim() || null
        editor
          .chain()
          .command(({tr}) => {
            tr.setNodeMarkup(entry.pos, undefined, {...node.attrs, linkHref})
            return true
          })
          .run()
      }
      linkPanel.classList.add("hidden")
      committingLink = false
    }

    linkInput.addEventListener("keydown", event => {
      if (event.key === "Enter") {
        event.preventDefault()
        commitLink()
      } else if (event.key === "Escape") {
        event.preventDefault()
        skipNextLinkBlurCommit = true
        linkPanel.classList.add("hidden")
        editor.commands.focus()
      }
    })

    linkInput.addEventListener("blur", () => {
      if (skipNextLinkBlurCommit) {
        skipNextLinkBlurCommit = false
        return
      }
      commitLink()
    })

    saveLinkButton.addEventListener("mousedown", event => {
      event.preventDefault()
      commitLink()
    })

    removeLinkButton.addEventListener("mousedown", event => {
      event.preventDefault()
      linkInput.value = ""
      commitLink()
    })

    linkButton.addEventListener("click", () => {
      const current = editor.state.doc.nodeAt(entry.pos)
      linkInput.value = (current && current.attrs.linkHref) || ""
      linkPanel.classList.remove("hidden")
      linkInput.focus()
    })

    linkFooter.appendChild(removeLinkButton)
    linkFooter.appendChild(saveLinkButton)
    linkPanel.appendChild(linkInput)
    linkPanel.appendChild(linkFooter)

    footer.appendChild(hint)
    footer.appendChild(saveButton)
    panel.appendChild(textarea)
    panel.appendChild(footer)
    buttonsRow.appendChild(button)
    buttonsRow.appendChild(linkButton)
    overlay.appendChild(panel)
    overlay.appendChild(linkPanel)
    overlay.appendChild(buttonsRow)
    entry.overlay = overlay
    entry.iconEl = iconEl
    entry.linkIconEl = linkIconEl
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

  function updateLinkIcon(iconEl, linkHref) {
    // Unlike alt text, a missing link isn't a defect -- most images
    // aren't linked -- so this never pulses/errors, just toggles solid
    // vs outline.
    const className = linkHref ? "hero-link-solid size-4" : "hero-link size-4"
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
        resizeObserver.observe(dom)
      }
      entry.pos = pos

      updateIcon(entry.iconEl, node.attrs.alt)
      updateLinkIcon(entry.linkIconEl, node.attrs.linkHref)

      // Flush with the image's own bottom edge, overlapping the image
      // (like tiptap-image-plus's own resize handles), rather than
      // sitting below it -- so it reads as part of the image, not a
      // separate, unrelated control floating near it. Measure the <img>
      // itself, not the wrapper dom (which is what we observe/select by
      // node position): tiptap-image-plus inflates its container to make
      // room for the resize handles while the image is selected, which
      // would otherwise make the icon track that larger box instead of
      // the actual image.
      const img = dom.querySelector("img.image-plus-img") || dom
      const targetRect = img.getBoundingClientRect()
      entry.overlay.style.top = "auto"
      entry.overlay.style.bottom = `${contentRect.bottom - targetRect.bottom}px`
      entry.overlay.style.right = `${contentRect.right - targetRect.right + 6}px`
    })

    for (const [dom, entry] of overlays) {
      if (seen.has(dom)) continue
      entry.overlay.remove()
      resizeObserver.unobserve(dom)
      overlays.delete(dom)
    }
  }

  editor.on("transaction", syncOverlays)
  window.addEventListener("resize", syncOverlays)
  syncOverlays()
}

const TABLE_MENU_ACTIONS = [
  {label: "Add column after", icon: "hero-plus", command: editor => editor.chain().focus().addColumnAfter().run()},
  {label: "Delete column", icon: "hero-minus", command: editor => editor.chain().focus().deleteColumn().run()},
  {label: "Add row after", icon: "hero-plus", command: editor => editor.chain().focus().addRowAfter().run()},
  {label: "Delete row", icon: "hero-minus", command: editor => editor.chain().focus().deleteRow().run()},
  {label: "Delete table", icon: "hero-trash", command: editor => editor.chain().focus().deleteTable().run()}
]

// A floating toolbar that only appears while the cursor is inside a
// table, anchored above it -- rather than always-visible buttons mixed
// in with bold/italic/etc, which stayed enabled (and misleadingly
// clickable) even with the cursor nowhere near a table. Mirrors
// buildAltTextEditor's per-node overlay approach: re-synced on every
// transaction, positioned via getBoundingClientRect against the same
// relatively-positioned `content` element.
function buildTableMenu(editor, content) {
  const menu = document.createElement("div")
  menu.className = "absolute z-10 join bg-base-100 shadow rounded-box hidden"
  menu.setAttribute("role", "toolbar")
  menu.setAttribute("aria-label", "Table")

  TABLE_MENU_ACTIONS.forEach(action => menu.appendChild(buildToolbarButton(action, editor)))

  // Keep focus (and the table selection the menu's own buttons act on)
  // inside the editor instead of moving it to the menu itself.
  menu.addEventListener("mousedown", event => event.preventDefault())

  function enclosingTablePos(state) {
    const {$from} = state.selection
    for (let depth = $from.depth; depth > 0; depth--) {
      if ($from.node(depth).type.name === "table") return $from.before(depth)
    }
    return null
  }

  function syncPosition() {
    const tablePos = enclosingTablePos(editor.state)
    const dom = tablePos == null ? null : editor.view.nodeDOM(tablePos)
    menu.classList.toggle("hidden", !(dom instanceof HTMLElement))
    if (!(dom instanceof HTMLElement)) return

    const contentRect = content.getBoundingClientRect()
    const targetRect = dom.getBoundingClientRect()
    menu.style.bottom = `${contentRect.bottom - targetRect.top + 6}px`
    menu.style.left = `${targetRect.left - contentRect.left}px`
  }

  editor.on("transaction", syncPosition)
  window.addEventListener("resize", syncPosition)
  syncPosition()

  return menu
}

// A popover anchored to its own toolbar button, not per-node like
// buildAltTextEditor's image overlays -- a link is an inline mark that
// can span arbitrary, possibly offscreen text, not a single block-level
// node with a stable DOM position to anchor against. Clicking the button
// opens it pre-filled with the current selection's link href (if any),
// so the same button both inserts a new link and edits/removes an
// existing one the cursor is inside. Images have their own dedicated
// link control instead (see buildAltTextEditor's per-image overlay) --
// marks like this one can't attach to a block-level node such as an
// image at all, regardless of the text selection this button reads.
function buildLinkEditor(editor) {
  const group = document.createElement("div")
  group.className = "join relative"

  const button = document.createElement("button")
  button.type = "button"
  button.className = "btn btn-sm btn-ghost join-item"
  button.title = "Insert link"
  button.setAttribute("aria-label", "Insert link")

  const iconEl = document.createElement("span")
  iconEl.className = "hero-link size-4"
  iconEl.setAttribute("aria-hidden", "true")
  button.appendChild(iconEl)

  const panel = document.createElement("div")
  panel.className = "card bg-base-100 shadow p-2 gap-2 hidden absolute top-full left-0 z-10 w-64"

  const input = document.createElement("input")
  input.type = "text"
  input.placeholder = "https://example.com"
  input.className = "input input-sm w-full"
  input.setAttribute("aria-label", "Link URL")
  // Same disassociation trick as buildAltTextEditor's textarea -- this
  // input lives inside the post's own <form>, and a plain Enter in a
  // text input submits its enclosing form by default.
  input.setAttribute("form", "tiptap-link-has-no-form")

  const footer = document.createElement("div")
  footer.className = "flex items-center justify-between gap-2"

  const removeButton = document.createElement("button")
  removeButton.type = "button"
  removeButton.className = "btn btn-xs btn-ghost"
  removeButton.textContent = "Remove link"
  removeButton.setAttribute("aria-label", "Remove link")

  const saveButton = document.createElement("button")
  saveButton.type = "button"
  saveButton.className = "btn btn-xs btn-primary"
  saveButton.textContent = "Save"
  saveButton.setAttribute("aria-label", "Save link")

  function openPanel() {
    const href = editor.getAttributes("link").href || ""
    input.value = href
    removeButton.classList.toggle("hidden", !href)
    panel.classList.remove("hidden")
    input.focus()
  }

  function closePanel() {
    panel.classList.add("hidden")
  }

  function save() {
    const url = input.value.trim()
    if (!url) {
      closePanel()
      return
    }

    if (editor.state.selection.empty && !editor.isActive("link")) {
      editor
        .chain()
        .focus()
        .insertContent({type: "text", text: url, marks: [{type: "link", attrs: {href: url}}]})
        .run()
    } else {
      editor.chain().focus().extendMarkRange("link").setLink({href: url}).run()
    }
    closePanel()
  }

  function removeLink() {
    editor.chain().focus().extendMarkRange("link").unsetLink().run()
    closePanel()
  }

  button.addEventListener("click", () => {
    if (panel.classList.contains("hidden")) openPanel()
    else closePanel()
  })

  input.addEventListener("keydown", event => {
    if (event.key === "Enter") {
      event.preventDefault()
      save()
    } else if (event.key === "Escape") {
      event.preventDefault()
      closePanel()
      editor.commands.focus()
    }
  })

  // mousedown (not click), same reasoning as buildAltTextEditor's save
  // button: it must run before the input's own blur.
  saveButton.addEventListener("mousedown", event => {
    event.preventDefault()
    save()
  })
  removeButton.addEventListener("mousedown", event => {
    event.preventDefault()
    removeLink()
  })

  editor.on("transaction", () => button.classList.toggle("btn-active", editor.isActive("link")))

  footer.appendChild(removeButton)
  footer.appendChild(saveButton)
  panel.appendChild(input)
  panel.appendChild(footer)
  group.appendChild(button)
  group.appendChild(panel)

  return group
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

const AUTOSAVE_DEBOUNCE_MS = 2500

export function mountEditor(mountEl) {
  const imageUpload = mountEl.dataset.tiptapImageUpload === "true"
  const hiddenInput = document.querySelector(mountEl.dataset.tiptapTarget)
  const autosaveUrl = mountEl.dataset.tiptapAutosaveUrl
  const content = document.createElement("div")
  content.className = "relative"
  mountEl.appendChild(content)

  const editor = new Editor({
    element: content,
    extensions: [
      StarterKit.configure({link: {openOnClick: false}}),
      ImagePlus,
      Table.configure({resizable: false}),
      TableRow,
      TableHeader,
      TableCell
    ],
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
    onUpdate: ({editor}) => {
      hiddenInput.value = editor.getHTML()
      scheduleAutosave()
    }
  })

  const groups = imageUpload ? [...TOOLBAR_GROUPS, insertImageToolbarGroup()] : TOOLBAR_GROUPS
  const toolbar = buildToolbar(editor, groups)
  toolbar.appendChild(buildLinkEditor(editor))
  mountEl.insertBefore(toolbar, content)
  buildAltTextEditor(editor, content)
  content.appendChild(buildTableMenu(editor, content))

  if (imageUpload) {
    const uploadContainer = document.querySelector("[data-post-embed-upload]")
    uploadContainer?.addEventListener("image-ready", ({detail: {url, alt}}) => {
      editor.chain().focus().setImage({src: url, alt: alt || ""}).run()
    })
  }

  const form = mountEl.closest("form")
  const titleInput = form?.querySelector("#post_title")
  let autosaveTimer = null
  let lastAutosaved = {title: titleInput?.value, story: hiddenInput.value}

  function scheduleAutosave() {
    if (!autosaveUrl) return
    if (autosaveTimer) clearTimeout(autosaveTimer)
    autosaveTimer = setTimeout(autosave, AUTOSAVE_DEBOUNCE_MS)
  }

  function autosave() {
    const title = titleInput?.value ?? ""
    const story = hiddenInput.value
    if (title === lastAutosaved.title && story === lastAutosaved.story) return
    lastAutosaved = {title, story}

    const csrfToken = document.querySelector("meta[name='csrf-token']")?.getAttribute("content")
    fetch(autosaveUrl, {
      method: "PATCH",
      headers: {"content-type": "application/json", "x-csrf-token": csrfToken},
      body: JSON.stringify({post: {title, story}})
    }).catch(() => {})
  }

  titleInput?.addEventListener("input", scheduleAutosave)

  if (form) {
    form.addEventListener("submit", () => {
      hiddenInput.value = editor.getHTML()
      if (autosaveTimer) clearTimeout(autosaveTimer)
    })
  }

  return {editor, hiddenInput, form}
}

export function mountAllEditors() {
  return Array.from(document.querySelectorAll("[data-tiptap-editor]")).map(mountEditor)
}
