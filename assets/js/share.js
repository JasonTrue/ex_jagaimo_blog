// Opens the device's share menu where there is one, else copies the link.
function setUpShareButton(button) {
  const label = button.querySelector("[data-share-label]")
  const original = label.textContent

  button.hidden = false
  button.addEventListener("click", async () => {
    const {shareUrl: url, shareTitle: title, shareCopied: copied} = button.dataset

    if (navigator.share) {
      // Rejects when the reader closes the menu without sharing.
      await navigator.share({url, title}).catch(() => {})
      return
    }

    try {
      await navigator.clipboard.writeText(url)
      label.textContent = copied
      setTimeout(() => { label.textContent = original }, 3000)
    } catch {
      // The clipboard is refused on plain http, or by the reader's settings.
      window.prompt(original, url)
    }
  })
}

document.querySelectorAll("button[data-share-url]").forEach(setUpShareButton)
