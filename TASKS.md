# Future work

- **Friendlier sudo-mode re-login flash message.** `require_sudo_mode/2` in
  `lib/ex_jagaimo_blog_web/user_auth.ex` currently flashes a generic
  "You must re-authenticate to access this page." when a session's last
  explicit login is too old (`Accounts.sudo_mode?/2`) for a
  sensitive/settings-changing route. Replace it with a message naming the
  page the user was headed to, e.g.:

  > "It's been a while since you last explicitly logged in and the page you
  > were navigating to, `<Page Name>`, requires 'sudo mode' because it can
  > change important settings. Please sign in again to confirm you want to
  > use this page."

  Needs a per-route human-readable page name (not just the path) threaded
  through to `require_sudo_mode/2` -- e.g. plug options on each route that
  uses it (currently just `UserSettingsController`), falling back to a
  generic phrase if a route omits one.

- **TipTap editor for the blog Description field.** `blog_form.html.heex`'s
  `description` input is currently a plain `<.input type="textarea">`
  (stores raw HTML, per the Description field's existing
  `<p>Blog by ...</p>`-style content). Posts already get a real rich-text
  editor (`assets/js/post_editor.js`, TipTap mounted via
  `data-tiptap-editor`/`data-tiptap-target`) -- wire the same mounting
  pattern up for the blog Description field so blog authors get the same
  editing experience post authors already have, instead of hand-writing
  HTML in a bare textarea.
