import { Editor, StarterKit, Image } from "../vendor/tiptap"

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

export function mountEditor(mountEl) {
  const hiddenInput = document.querySelector(mountEl.dataset.tiptapTarget)
  const content = document.createElement("div")
  mountEl.appendChild(content)

  const editor = new Editor({
    element: content,
    extensions: [StarterKit, Image],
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
  }

  return {editor, hiddenInput, form}
}

export function mountAllEditors() {
  return Array.from(document.querySelectorAll("[data-tiptap-editor]")).map(mountEditor)
}
