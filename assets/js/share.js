// The share dialog's "Other" button, which copies the post's link.
async function copy(text, button) {
  // Missing on plain http, and may be refused by the reader's settings.
  if (navigator.clipboard) {
    try {
      await navigator.clipboard.writeText(text)
      return true
    } catch { /* try the older way */ }
  }

  const field = document.createElement("textarea")
  field.value = text
  field.readOnly = true
  field.className = "fixed opacity-0"
  button.after(field)
  field.select()
  const copied = document.execCommand("copy")
  field.remove()
  button.focus()
  return copied
}

document.querySelectorAll("button[data-copy]").forEach(button => {
  const label = button.querySelector("[data-copy-label]")
  const original = label.textContent

  button.hidden = false
  button.addEventListener("click", async () => {
    const copied = await copy(button.dataset.copy, button)
    label.textContent = copied ? button.dataset.copied : button.dataset.copy
  })
  button.closest("[popover]").addEventListener("toggle", event => {
    if (event.newState === "open") label.textContent = original
  })
})
