import { Editor, StarterKit, ImagePlus as BaseImagePlus, TableKit, moveTableRow, moveTableColumn } from "../vendor/tiptap"
import { YoutubeVideo, buildVideoButton, pasteYoutubeVideo } from "./youtube_video"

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

const HANDLE_THICKNESS = 6
const HANDLE_GRIP_THICKNESS = 12
const HANDLE_GRIP_LENGTH = 24
const HANDLE_GAP = 4

// Applied to every table except the one currently being edited (which
// gets its handles/highlight instead), as a faint signal that content
// that might not otherwise look like a table -- e.g. a single-row,
// borderless layout table -- actually is one.
const INACTIVE_TABLE_OUTLINE_CLASSES = ["outline-1", "outline-dotted", "outline-offset-2", "outline-base-content/30"]

// The position of the table node containing the current selection, if
// any -- used to gate both buildTableMenu's "Delete table" control and
// buildTableHandles' grips on the cursor actually being inside a table,
// rather than showing them for every table in the document regardless
// of where the cursor is.
function enclosingTablePos(state) {
  const {$from} = state.selection
  for (let depth = $from.depth; depth > 0; depth--) {
    if ($from.node(depth).type.name === "table") return $from.before(depth)
  }
  return null
}

// Position right before the cell at (rowIndex, colIndex) in the table
// starting at tablePos -- i.e. what a doc.descendants callback's own
// `pos` argument would report for that cell, which is what
// setCellSelection's anchorCell/headCell expect. Always recomputed
// fresh from the current doc right before use, never cached, since
// every table-editing command shifts every position after the edit.
function cellPosInRow(doc, tablePos, rowIndex, colIndex = 0) {
  const tableNode = doc.nodeAt(tablePos)
  let pos = tablePos + 1
  for (let r = 0; r < tableNode.childCount; r++) {
    const rowNode = tableNode.child(r)
    if (r === rowIndex) {
      let cellPos = pos + 1
      for (let c = 0; c < colIndex; c++) cellPos += rowNode.child(c).nodeSize
      return cellPos
    }
    pos += rowNode.nodeSize
  }
  return null
}

// Row/column "grip" handles -- faint, brightening on hover -- shown on
// every table in the document at all times while the editor is
// editable, unlike buildTableMenu's "Delete table" control, which only
// appears once the cursor is inside that specific table. Clicking a
// handle opens a small menu of actions scoped to that one row/column;
// the menu's contents (which move direction is offered, whether the
// header-row toggle appears) are rebuilt from scratch every time it
// opens, based on that row/column's position *at that moment* -- never
// stale, since rows/columns can be added, removed, or reordered
// between one open and the next.
function buildTableHandles(editor, content) {
  const tables = new Map() // table DOM -> {rowHandles: [], colHandles: []}

  const popup = document.createElement("div")
  popup.className = "absolute z-20 card bg-base-100 shadow p-1 gap-0.5 hidden flex flex-col"
  // Keep focus (and the selection a menu item's own command acts on)
  // inside the editor instead of moving it to the popup.
  popup.addEventListener("mousedown", event => event.preventDefault())
  content.appendChild(popup)
  let openHandle = null

  // Shows which row/column a just-opened menu would act on. Tracked as
  // {kind, tablePos, index} (rather than just repositioning once at
  // open time) so it can be kept in sync -- or closed, if it's no
  // longer valid -- across a resize or an unrelated edit while the
  // menu stays open.
  const highlight = document.createElement("div")
  highlight.className = "absolute z-0 bg-primary/10 pointer-events-none hidden"
  highlight.dataset.role = "table-highlight"
  content.appendChild(highlight)
  let activeSelection = null

  function tableDomAt(tablePos) {
    const wrapperDom = editor.view.nodeDOM(tablePos)
    return wrapperDom instanceof HTMLElement ? wrapperDom.querySelector("table") : null
  }

  function highlightRow(tablePos, rowIndex) {
    const tableDom = tableDomAt(tablePos)
    if (!tableDom || !tableDom.rows[rowIndex]) return false

    const contentRect = content.getBoundingClientRect()
    const tableRect = tableDom.getBoundingClientRect()
    const rowRect = tableDom.rows[rowIndex].getBoundingClientRect()
    highlight.style.left = `${tableRect.left - contentRect.left}px`
    highlight.style.width = `${tableRect.width}px`
    highlight.style.top = `${rowRect.top - contentRect.top}px`
    highlight.style.height = `${rowRect.height}px`
    highlight.classList.remove("hidden")
    return true
  }

  function highlightColumn(tablePos, colIndex) {
    const tableDom = tableDomAt(tablePos)
    if (!tableDom || !tableDom.rows[0] || !tableDom.rows[0].cells[colIndex]) return false

    const contentRect = content.getBoundingClientRect()
    const tableRect = tableDom.getBoundingClientRect()
    const cellRect = tableDom.rows[0].cells[colIndex].getBoundingClientRect()
    highlight.style.top = `${tableRect.top - contentRect.top}px`
    highlight.style.height = `${tableRect.height}px`
    highlight.style.left = `${cellRect.left - contentRect.left}px`
    highlight.style.width = `${cellRect.width}px`
    highlight.classList.remove("hidden")
    return true
  }

  function closePopup() {
    popup.classList.add("hidden")
    highlight.classList.add("hidden")
    openHandle = null
    activeSelection = null
  }

  // Closes the popup on any click outside it or its own trigger handle
  // -- e.g. clicking elsewhere in the editor, or a different handle
  // (whose own click handler opens its menu right after this runs).
  document.addEventListener("mousedown", event => {
    if (popup.contains(event.target)) return
    if (openHandle && openHandle.contains(event.target)) return
    closePopup()
  })

  function menuButton(label, onClick) {
    const button = document.createElement("button")
    button.type = "button"
    button.className = "btn btn-xs btn-ghost justify-start"
    button.textContent = label
    button.setAttribute("aria-label", label)
    button.addEventListener("mousedown", event => event.preventDefault())
    button.addEventListener("click", () => {
      onClick()
      closePopup()
    })
    return button
  }

  function positionPopupNear(handle, kind) {
    const contentRect = content.getBoundingClientRect()
    const handleRect = handle.getBoundingClientRect()
    if (kind === "row") {
      popup.style.top = `${handleRect.top - contentRect.top}px`
      popup.style.left = `${handleRect.right - contentRect.left + HANDLE_GAP}px`
    } else {
      popup.style.top = `${handleRect.bottom - contentRect.top + HANDLE_GAP}px`
      popup.style.left = `${handleRect.left - contentRect.left}px`
    }
  }

  function openRowMenu(handle, tablePos, rowIndex) {
    const tableNode = editor.state.doc.nodeAt(tablePos)
    const rowCount = tableNode.childCount

    function withRowCell(fn) {
      const pos = cellPosInRow(editor.state.doc, tablePos, rowIndex, 0)
      if (pos == null) return
      fn(pos)
    }

    popup.replaceChildren(
      menuButton("Add row above", () =>
        withRowCell(pos =>
          editor.chain().focus().setCellSelection({anchorCell: pos, headCell: pos}).addRowBefore().run()
        )
      ),
      menuButton("Add row below", () =>
        withRowCell(pos =>
          editor.chain().focus().setCellSelection({anchorCell: pos, headCell: pos}).addRowAfter().run()
        )
      )
    )
    if (rowIndex > 0) {
      popup.appendChild(
        menuButton("Move row up", () =>
          moveTableRow({from: rowIndex, to: rowIndex - 1, pos: tablePos + 1})(editor.state, editor.view.dispatch)
        )
      )
    }
    if (rowIndex < rowCount - 1) {
      popup.appendChild(
        menuButton("Move row down", () =>
          moveTableRow({from: rowIndex, to: rowIndex + 1, pos: tablePos + 1})(editor.state, editor.view.dispatch)
        )
      )
    }
    if (rowIndex === 0) {
      popup.appendChild(
        menuButton("Header row", () =>
          withRowCell(pos =>
            editor.chain().focus().setCellSelection({anchorCell: pos, headCell: pos}).toggleHeaderRow().run()
          )
        )
      )
    }
    popup.appendChild(
      menuButton("Delete row", () =>
        withRowCell(pos =>
          editor.chain().focus().setCellSelection({anchorCell: pos, headCell: pos}).deleteRow().run()
        )
      )
    )

    positionPopupNear(handle, "row")
    popup.classList.remove("hidden")
    openHandle = handle
    activeSelection = {kind: "row", tablePos, index: rowIndex}
    highlightRow(tablePos, rowIndex)
  }

  function openColumnMenu(handle, tablePos, colIndex) {
    const tableNode = editor.state.doc.nodeAt(tablePos)
    const colCount = tableNode.firstChild.childCount

    function withColumnCell(fn) {
      const pos = cellPosInRow(editor.state.doc, tablePos, 0, colIndex)
      if (pos == null) return
      fn(pos)
    }

    popup.replaceChildren(
      menuButton("Add column left", () =>
        withColumnCell(pos =>
          editor.chain().focus().setCellSelection({anchorCell: pos, headCell: pos}).addColumnBefore().run()
        )
      ),
      menuButton("Add column right", () =>
        withColumnCell(pos =>
          editor.chain().focus().setCellSelection({anchorCell: pos, headCell: pos}).addColumnAfter().run()
        )
      )
    )
    if (colIndex > 0) {
      popup.appendChild(
        menuButton("Move column left", () =>
          moveTableColumn({from: colIndex, to: colIndex - 1, pos: tablePos + 1})(editor.state, editor.view.dispatch)
        )
      )
    }
    if (colIndex < colCount - 1) {
      popup.appendChild(
        menuButton("Move column right", () =>
          moveTableColumn({from: colIndex, to: colIndex + 1, pos: tablePos + 1})(editor.state, editor.view.dispatch)
        )
      )
    }
    popup.appendChild(
      menuButton("Delete column", () =>
        withColumnCell(pos =>
          editor.chain().focus().setCellSelection({anchorCell: pos, headCell: pos}).deleteColumn().run()
        )
      )
    )

    positionPopupNear(handle, "column")
    popup.classList.remove("hidden")
    openHandle = handle
    activeSelection = {kind: "column", tablePos, index: colIndex}
    highlightColumn(tablePos, colIndex)
  }

  // The handle itself is a thin hit area spanning the whole row/column --
  // easy to click anywhere along its length -- showing a roughly 1px
  // line its full length, plus a thicker "grip" nub centered within it
  // (sized in syncHandlesFor, below), both faint by default and brought
  // to the active color together on hover. Both are centered via the
  // handle's own box as a positioned ancestor (it's already `absolute`),
  // so neither needs to know the handle's exact size to center itself.
  function buildHandle(kind) {
    const handle = document.createElement("button")
    handle.type = "button"
    handle.className = "absolute z-10 group"
    handle.addEventListener("mousedown", event => event.preventDefault())

    const line = document.createElement("span")
    line.setAttribute("aria-hidden", "true")
    line.className =
      kind === "row"
        ? "absolute inset-y-0.5 left-1/2 -translate-x-1/2 w-px bg-base-content/20 group-hover:bg-primary transition-colors"
        : "absolute inset-x-0.5 top-1/2 -translate-y-1/2 h-px bg-base-content/20 group-hover:bg-primary transition-colors"
    handle.appendChild(line)

    const grip = document.createElement("span")
    grip.setAttribute("aria-hidden", "true")
    grip.className =
      "absolute top-1/2 left-1/2 -translate-x-1/2 -translate-y-1/2 rounded-full bg-base-content/20 group-hover:bg-primary transition-colors"
    handle.appendChild(grip)

    return handle
  }

  function ensureEntry(tableDom) {
    let entry = tables.get(tableDom)
    if (!entry) {
      entry = {rowHandles: [], colHandles: []}
      tables.set(tableDom, entry)
    }
    return entry
  }

  function syncHandlesFor(wrapperDom, tablePos) {
    const tableDom = wrapperDom.querySelector("table")
    if (!tableDom) return
    const tableNode = editor.state.doc.nodeAt(tablePos)
    if (!tableNode) return

    const entry = ensureEntry(tableDom)
    const contentRect = content.getBoundingClientRect()
    const tableRect = tableDom.getBoundingClientRect()

    const rowCount = tableNode.childCount
    while (entry.rowHandles.length < rowCount) {
      const handle = buildHandle("row")
      content.appendChild(handle)
      entry.rowHandles.push(handle)
    }
    while (entry.rowHandles.length > rowCount) {
      entry.rowHandles.pop().remove()
    }
    entry.rowHandles.forEach((handle, r) => {
      const rowRect = tableDom.rows[r].getBoundingClientRect()
      handle.style.top = `${rowRect.top - contentRect.top}px`
      handle.style.left = `${tableRect.left - contentRect.left - HANDLE_THICKNESS - HANDLE_GAP}px`
      handle.style.width = `${HANDLE_THICKNESS}px`
      handle.style.height = `${rowRect.height}px`
      const grip = handle.lastElementChild
      grip.style.width = `${HANDLE_GRIP_THICKNESS}px`
      grip.style.height = `${Math.min(HANDLE_GRIP_LENGTH, rowRect.height)}px`
      const label = `Row ${r + 1} handle`
      handle.setAttribute("aria-label", label)
      handle.title = label
      handle.onclick = () => {
        if (openHandle === handle) {
          closePopup()
          return
        }
        openRowMenu(handle, tablePos, r)
      }
    })

    const colCount = tableNode.firstChild ? tableNode.firstChild.childCount : 0
    while (entry.colHandles.length < colCount) {
      const handle = buildHandle("column")
      content.appendChild(handle)
      entry.colHandles.push(handle)
    }
    while (entry.colHandles.length > colCount) {
      entry.colHandles.pop().remove()
    }
    entry.colHandles.forEach((handle, c) => {
      const cellRect = tableDom.rows[0].cells[c].getBoundingClientRect()
      handle.style.left = `${cellRect.left - contentRect.left}px`
      handle.style.top = `${tableRect.top - contentRect.top - HANDLE_THICKNESS - HANDLE_GAP}px`
      handle.style.width = `${cellRect.width}px`
      handle.style.height = `${HANDLE_THICKNESS}px`
      const grip = handle.lastElementChild
      grip.style.height = `${HANDLE_GRIP_THICKNESS}px`
      grip.style.width = `${Math.min(HANDLE_GRIP_LENGTH, cellRect.width)}px`
      const label = `Column ${c + 1} handle`
      handle.setAttribute("aria-label", label)
      handle.title = label
      handle.onclick = () => {
        if (openHandle === handle) {
          closePopup()
          return
        }
        openColumnMenu(handle, tablePos, c)
      }
    })
  }

  function sync() {
    // Only the table the cursor is actually inside gets handles -- same
    // gating as buildTableMenu's "Delete table" control -- rather than
    // every table in the document at all times.
    const activeTablePos = enclosingTablePos(editor.state)

    // Every *other* table gets a dotted outline instead, so it still
    // reads as a table even with no handles showing.
    editor.state.doc.descendants((node, pos) => {
      if (node.type.name !== "table") return
      const wrapperDom = editor.view.nodeDOM(pos)
      const tableDom = wrapperDom instanceof HTMLElement ? wrapperDom.querySelector("table") : null
      if (!tableDom) return
      if (pos === activeTablePos) {
        tableDom.classList.remove(...INACTIVE_TABLE_OUTLINE_CLASSES)
      } else {
        tableDom.classList.add(...INACTIVE_TABLE_OUTLINE_CLASSES)
      }
    })

    const seen = new Set()
    if (activeTablePos != null) {
      const wrapperDom = editor.view.nodeDOM(activeTablePos)
      const tableDom = wrapperDom instanceof HTMLElement ? wrapperDom.querySelector("table") : null
      if (tableDom) {
        seen.add(tableDom)
        syncHandlesFor(wrapperDom, activeTablePos)
      }
    }

    for (const [tableDom, entry] of tables) {
      if (seen.has(tableDom)) continue
      entry.rowHandles.forEach(handle => handle.remove())
      entry.colHandles.forEach(handle => handle.remove())
      tables.delete(tableDom)
    }

    // If the handle the open popup belongs to got removed (its row/
    // column was deleted, its whole table was, or the cursor just left
    // the table), just close it -- reopening is one click away, and
    // there's no row/column index left for it to safely keep acting on.
    if (openHandle && !document.contains(openHandle)) {
      closePopup()
    } else if (activeSelection) {
      const ok =
        activeSelection.kind === "row"
          ? highlightRow(activeSelection.tablePos, activeSelection.index)
          : highlightColumn(activeSelection.tablePos, activeSelection.index)
      if (!ok) closePopup()
    }
  }

  editor.on("transaction", sync)
  window.addEventListener("resize", sync)
  sync()
}

const TABLE_MENU_ACTIONS = [
  {label: "Delete table", icon: "hero-trash", command: editor => editor.chain().focus().deleteTable().run()}
]

// A floating toolbar that only appears while the cursor is inside a
// table, anchored above it -- rather than an always-visible button
// mixed in with bold/italic/etc, which stayed enabled (and misleadingly
// clickable) even with the cursor nowhere near a table. Row/column
// add/move/delete controls live in buildTableHandles' per-row/column
// handles instead, which (unlike this) aren't cursor-gated at all.
// Mirrors buildAltTextEditor's per-node overlay approach: re-synced on
// every transaction, positioned via getBoundingClientRect against the
// same relatively-positioned `content` element.
function buildTableMenu(editor, content) {
  const menu = document.createElement("div")
  menu.className = "absolute z-10 join bg-base-100 shadow rounded-box hidden"
  menu.setAttribute("role", "toolbar")
  menu.setAttribute("aria-label", "Table")

  TABLE_MENU_ACTIONS.forEach(action => menu.appendChild(buildToolbarButton(action, editor)))

  // Keep focus (and the table selection the menu's own buttons act on)
  // inside the editor instead of moving it to the menu itself.
  menu.addEventListener("mousedown", event => event.preventDefault())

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
  toolbar.className = "relative flex flex-wrap gap-2 bg-base-200 rounded-box p-2 mb-2"

  groups.forEach(actions => {
    const group = document.createElement("div")
    group.className = "join"

    actions.forEach(action => group.appendChild(buildToolbarButton(action, editor)))

    toolbar.appendChild(group)
  })

  return toolbar
}

const AUTOSAVE_DEBOUNCE_MS = 2500
const MAX_WAIT_FOR_AUTOSAVE_MS = 5000

// Returns an "image-ready" listener that inserts each uploaded image.
//
// Inserting an image leaves it selected, and inserting at a selected image
// replaces it. That's right when the author selected it, but not when it's
// only selected because it was just uploaded. So until the selection next
// changes, further uploads go beside the previous ones, in the order they
// were picked.
function insertUploadedImages(editor) {
  let recent = []
  let inserting = false
  editor.on("selectionUpdate", () => { if (!inserting) recent = [] })

  function positionBesideRecent(order) {
    const next = recent.find(image => image.order > order)
    const neighbour = next || recent[recent.length - 1]
    let position = null
    editor.state.doc.descendants((node, pos) => {
      if (node.type.name !== "imagePlus" || node.attrs.src !== neighbour?.url) return
      position = next ? pos : pos + node.nodeSize
    })
    return position
  }

  return ({detail: {url, alt, order}}) => {
    const attrs = {src: url, alt: alt || ""}
    const position = positionBesideRecent(order)
    const chain = editor.chain().focus()

    inserting = true
    if (position === null) {
      recent = []
      chain.setImage(attrs).run()
    } else {
      chain.insertContentAt(position, {type: "imagePlus", attrs}).run()
    }
    inserting = false

    recent = [...recent, {url, order}].sort((a, b) => a.order - b.order)
  }
}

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
      TableKit.configure({table: {resizable: false}}),
      YoutubeVideo
    ],
    content: hiddenInput.value,
    editorProps: {
      attributes: {
        class: "prose max-w-none dark:prose-invert whitespace-pre-wrap border border-base-300 rounded-box p-3 min-h-48 focus:outline-none"
      },
      handlePaste: (_view, event) => {
        const file = imageUpload && imageFileFrom(event.clipboardData)
        if (!file) return pasteYoutubeVideo(editor, event.clipboardData)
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
  toolbar.appendChild(buildVideoButton(editor))
  mountEl.insertBefore(toolbar, content)
  buildAltTextEditor(editor, content)
  content.appendChild(buildTableMenu(editor, content))
  buildTableHandles(editor, content)

  if (imageUpload) {
    const uploadContainer = document.querySelector("[data-post-embed-upload]")
    uploadContainer?.addEventListener("image-ready", insertUploadedImages(editor))
  }

  const form = mountEl.closest("form")
  const titleInput = form?.elements["post[title]"]
  let autosaveTimer = null
  let lastAutosaved = {title: titleInput?.value, story: hiddenInput.value}
  let lastRequest = Promise.resolve()
  let requestsPending = 0
  let submitting = false

  function scheduleAutosave() {
    if (!autosaveUrl || submitting) return
    if (autosaveTimer) clearTimeout(autosaveTimer)
    autosaveTimer = setTimeout(autosave, AUTOSAVE_DEBOUNCE_MS)
  }

  function autosave() {
    const title = titleInput?.value
    const story = hiddenInput.value
    if (title === lastAutosaved.title && story === lastAutosaved.story) return
    lastAutosaved = {title, story}

    const csrfToken = document.querySelector("meta[name='csrf-token']")?.getAttribute("content")
    // One at a time, so an earlier autosave can't arrive last.
    requestsPending += 1
    lastRequest = lastRequest.then(() => submitting ? null : fetch(autosaveUrl, {
      method: "PATCH",
      headers: {"content-type": "application/json", "x-csrf-token": csrfToken},
      body: JSON.stringify({post: {title, story}})
    })).catch(() => {}).finally(() => { requestsPending -= 1 })
  }

  // Saves anything still waiting for the autosave delay, and resolves once
  // it's stored.
  function saveNow() {
    if (autosaveTimer) clearTimeout(autosaveTimer)
    if (autosaveUrl) autosave()
    return lastRequest
  }

  titleInput?.addEventListener("input", scheduleAutosave)

  if (form) {
    // An autosave that arrived after the form would look like newer changes, so
    // the form waits for one that's being sent.
    let waited = false
    form.addEventListener("submit", event => {
      hiddenInput.value = editor.getHTML()
      if (autosaveTimer) clearTimeout(autosaveTimer)
      if (requestsPending === 0 || waited) return

      event.preventDefault()
      if (submitting) return
      submitting = true
      const timeout = new Promise(resolve => setTimeout(resolve, MAX_WAIT_FOR_AUTOSAVE_MS))
      Promise.race([lastRequest, timeout]).then(() => {
        waited = true
        form.requestSubmit()
      })
    })

    // Browsers can bring the page back as it was when the author returns to it.
    window.addEventListener("pageshow", () => {
      submitting = false
      waited = false
    })
  }

  return {editor, hiddenInput, form, saveNow}
}

export function mountAllEditors() {
  return Array.from(document.querySelectorAll("[data-tiptap-editor]")).map(mountEditor)
}
