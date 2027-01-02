import { Image } from "../vendor/tiptap"

// The vendored bundle doesn't export TipTap's Node itself.
const Node = Image.constructor

const HOSTS = ["youtube.com", "music.youtube.com", "youtube-nocookie.com", "youtu.be"]

// Seconds from "90", "90s" or "1h2m3s".
function parseStart(time) {
  const [, hours, minutes, seconds] = /^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s?)?$/.exec(time || "") || []
  return Number(hours || 0) * 3600 + Number(minutes || 0) * 60 + Number(seconds || 0) || null
}

// The video that an address is for, or null if it isn't a YouTube video's.
export function parseYoutubeUrl(text) {
  const trimmed = text.trim()
  if (/\s/.test(trimmed)) return null

  let url
  try {
    url = new URL(/^https?:\/\//i.test(trimmed) ? trimmed : `https://${trimmed}`)
  } catch {
    return null
  }

  const host = url.hostname.replace(/^(www|m)\./, "")
  if (!HOSTS.includes(host)) return null

  const path = url.pathname.split("/").filter(Boolean)
  const videoId = host === "youtu.be" ? path[0] :
    path[0] === "watch" ? url.searchParams.get("v") :
    ["embed", "shorts", "live", "v"].includes(path[0]) ? path[1] : null
  if (!/^[\w-]{11}$/.test(videoId || "")) return null

  return {videoId, start: parseStart(url.searchParams.get("t") || url.searchParams.get("start"))}
}

// Written the way TipTap's own YouTube extension does it. Posts keep this HTML,
// and EmbedVideosForYoutubeMarkers wrote the same.
export const YoutubeVideo = Node.create({
  name: "youtube",
  group: "block",
  atom: true,
  draggable: true,
  addAttributes() {
    return {videoId: {default: null, rendered: false}, start: {default: null, rendered: false}}
  },
  parseHTML() {
    return [{tag: "iframe[src]", getAttrs: el => parseYoutubeUrl(el.getAttribute("src")) || false}]
  },
  renderHTML({node: {attrs: {videoId, start}}}) {
    return ["div", {"data-youtube-video": ""}, ["iframe", {
      src: `https://www.youtube-nocookie.com/embed/${videoId}${start ? `?start=${start}` : ""}`,
      title: "YouTube video",
      loading: "lazy",
      // YouTube refuses to play a video without a referrer.
      referrerpolicy: "strict-origin-when-cross-origin",
      allow: "encrypted-media; fullscreen; picture-in-picture",
      allowfullscreen: "true"
    }]]
  }
})

export function insertYoutubeVideo(editor, video) {
  editor.chain().focus().insertContent({type: "youtube", attrs: video}).run()
}

// A YouTube address pasted on a line of its own becomes a video. Elsewhere it's
// left to be pasted as a link.
export function pasteYoutubeVideo(editor, clipboardData) {
  const {selection} = editor.state
  const {parent} = selection.$from
  if (!selection.empty || parent.type.name !== "paragraph" || parent.content.size > 0) return false

  const video = parseYoutubeUrl(clipboardData?.getData("text/plain") || "")
  if (video) insertYoutubeVideo(editor, video)
  return Boolean(video)
}

export function buildVideoButton(editor) {
  const group = document.createElement("div")
  group.className = "join"

  const button = document.createElement("button")
  button.type = "button"
  button.className = "btn btn-sm btn-ghost join-item"
  button.title = "Insert YouTube video"
  button.setAttribute("aria-label", "Insert YouTube video")
  button.innerHTML = `<span class="hero-video-camera size-4" aria-hidden="true"></span>`

  const panel = document.createElement("div")
  panel.className = "card bg-base-100 shadow p-2 gap-2 hidden absolute top-full inset-x-0 mx-auto z-10 max-w-sm"

  const input = document.createElement("input")
  input.type = "text"
  input.placeholder = "https://www.youtube.com/watch?v=..."
  input.className = "input input-sm w-full"
  input.setAttribute("aria-label", "YouTube address")
  // Keeps Enter from submitting the post's form.
  input.setAttribute("form", "tiptap-video-has-no-form")

  const error = document.createElement("p")
  error.className = "text-sm text-error hidden"
  error.setAttribute("role", "alert")

  const insertButton = document.createElement("button")
  insertButton.type = "button"
  insertButton.className = "btn btn-xs btn-primary self-end"
  insertButton.textContent = "Insert"

  function closePanel() {
    panel.classList.add("hidden")
  }

  function insert() {
    const video = parseYoutubeUrl(input.value)
    error.textContent = video ? "" : "That isn't the address of a YouTube video."
    error.classList.toggle("hidden", Boolean(video))
    if (!video) return
    closePanel()
    insertYoutubeVideo(editor, video)
  }

  button.addEventListener("click", () => {
    if (!panel.classList.contains("hidden")) return closePanel()
    input.value = ""
    error.classList.add("hidden")
    panel.classList.remove("hidden")
    input.focus()
  })

  input.addEventListener("keydown", event => {
    if (event.key === "Enter") {
      event.preventDefault()
      insert()
    } else if (event.key === "Escape") {
      event.preventDefault()
      closePanel()
      editor.commands.focus()
    }
  })

  insertButton.addEventListener("click", insert)

  panel.append(input, error, insertButton)
  group.append(button, panel)
  return group
}
