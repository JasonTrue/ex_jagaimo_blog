import { Editor, StarterKit } from "../vendor/tiptap"

const TOOLBAR_ACTIONS = [
  {label: "Bold", command: editor => editor.chain().focus().toggleBold().run(), isActive: editor => editor.isActive("bold")},
  {label: "Italic", command: editor => editor.chain().focus().toggleItalic().run(), isActive: editor => editor.isActive("italic")},
  {label: "H2", command: editor => editor.chain().focus().toggleHeading({level: 2}).run(), isActive: editor => editor.isActive("heading", {level: 2})},
  {label: "H3", command: editor => editor.chain().focus().toggleHeading({level: 3}).run(), isActive: editor => editor.isActive("heading", {level: 3})},
  {label: "Bullet list", command: editor => editor.chain().focus().toggleBulletList().run(), isActive: editor => editor.isActive("bulletList")},
  {label: "Numbered list", command: editor => editor.chain().focus().toggleOrderedList().run(), isActive: editor => editor.isActive("orderedList")},
  {label: "Quote", command: editor => editor.chain().focus().toggleBlockquote().run(), isActive: editor => editor.isActive("blockquote")},
  {label: "Undo", command: editor => editor.chain().focus().undo().run()},
  {label: "Redo", command: editor => editor.chain().focus().redo().run()}
]

function buildToolbar(editor) {
  const toolbar = document.createElement("div")
  toolbar.className = "tiptap-toolbar"

  TOOLBAR_ACTIONS.forEach(({label, command, isActive}) => {
    const button = document.createElement("button")
    button.type = "button"
    button.textContent = label
    button.addEventListener("click", () => command(editor))

    if (isActive) {
      editor.on("transaction", () => button.classList.toggle("is-active", isActive(editor)))
    }

    toolbar.appendChild(button)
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
      attributes: {class: "prose max-w-none dark:prose-invert focus:outline-none"}
    },
    onUpdate: ({editor}) => { hiddenInput.value = editor.getHTML() }
  })

  mountEl.insertBefore(buildToolbar(editor), content)

  const form = mountEl.closest("form")
  if (form) {
    form.addEventListener("submit", () => { hiddenInput.value = editor.getHTML() })
  }
}

document.querySelectorAll("[data-tiptap-editor]").forEach(mountEditor)
