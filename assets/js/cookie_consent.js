// Progressively enhances the cookie-consent form (see
// ExJagaimoBlogWeb.CoreComponents.cookie_consent_form/1) to submit via
// fetch and update the page in place, instead of a full navigation. If
// this script fails to load or run, the form's plain action/method still
// works and CookieConsentController redirects back to return_to as usual.

const CHECK_CLASS_BY_STATUS = {
  accepted: "hero-check-circle-solid size-8 text-white",
  rejected: "hero-check-circle-solid size-8 text-success"
}

function updateCheckmark(form, status) {
  form.querySelectorAll("[data-cookie-consent-check]").forEach(el => el.remove())

  const button = form.querySelector(`button[value="${status}"]`)
  if (!button) return

  const check = document.createElement("span")
  check.setAttribute("role", "img")
  check.setAttribute("aria-label", form.dataset.checkLabel || "")
  check.className = CHECK_CLASS_BY_STATUS[status] || ""
  check.setAttribute("data-cookie-consent-check", "")
  button.appendChild(check)
}

function updateStatusText(form, status) {
  const section = form.closest("[data-cookie-consent-section]")
  const statusEl = section && section.querySelector("[data-cookie-consent-status]")
  if (!statusEl) return

  const text =
    status === "accepted" ? form.dataset.statusAcceptedText :
    status === "rejected" ? form.dataset.statusRejectedText :
    form.dataset.statusPendingText

  if (text) statusEl.textContent = text
}

function removeBannerIfAny(form) {
  const section = form.closest("[data-cookie-consent-section]")
  if (section && "cookieConsentBanner" in section.dataset) section.remove()
}

function applyAnalyticsConsent(form, status) {
  const gaId = form.dataset.googleAnalytics
  if (!gaId) return

  if (status === "accepted") {
    window[`ga-disable-${gaId}`] = false
    if (window.gtag) return

    const script = document.createElement("script")
    script.async = true
    script.src = `https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(gaId)}`
    document.head.appendChild(script)

    window.dataLayer = window.dataLayer || []
    window.gtag = function gtag() { window.dataLayer.push(arguments) }
    window.gtag("js", new Date())
    window.gtag("config", gaId)
  } else {
    window[`ga-disable-${gaId}`] = true
  }
}

document.addEventListener("submit", event => {
  const form = event.target
  if (!(form instanceof HTMLFormElement) || !form.classList.contains("js-cookie-consent-form")) {
    return
  }

  const status = event.submitter && event.submitter.value
  if (!status) return

  event.preventDefault()

  const formData = new FormData(form)
  formData.set("status", status)

  fetch(form.action, {
    method: "POST",
    body: formData,
    headers: {"X-Requested-With": "XMLHttpRequest"}
  }).then(response => {
    if (!response.ok) throw new Error(`cookie-consent request failed: ${response.status}`)

    applyAnalyticsConsent(form, status)

    const allForms = document.querySelectorAll(".js-cookie-consent-form")
    allForms.forEach(otherForm => {
      updateCheckmark(otherForm, status)
      updateStatusText(otherForm, status)
      removeBannerIfAny(otherForm)
    })
  }).catch(() => {
    // The fetch (or the server) failed -- fall back to a real submit so
    // the visitor's choice still gets recorded via the normal redirect.
    form.submit()
  })
})
