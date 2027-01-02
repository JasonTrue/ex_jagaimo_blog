# ExJagaimoBlog

I'm playing around with a blogging application. As of the time of this
writing, I've only spent a couple of partial days hacking on this, so it's not very
interesting yet.

The initial goals are to replace a half-completed Rails app that I started ages
ago and never had time to finish. That repository is [here](https://github.com/JasonTrue/jagaimoblog)
but is private.

I figure making the repo public is worthwhile just because almost all of my other Elixir
code is owned by employers or consulting clients, and I'd like to at least have some
sort of public demonstration of the programming language I spend most of my work hours
writing in.

That said, this codebase isn't expected to ever be particularly robust; it's a side
project whose predecessor I'd largely been neglecting.

The current features:

- Models blogs, posts, comments.
- Shows readers' comments from the old blog, which its authors can hide. New comments can't be added yet.
- Keeps each post's date in the time zone its blog used when it was published.
- Publishes a post at a chosen time, and only then tells search, feed subscribers and the summary writer.
- Has a sort of "magazine" view see (LandingController) that's routed by
domain name.
- Has some sort of historical archive view (organized by year/month/day)
- Not important to you, but migrates my old Rails-based database schema to use
Ecto conventions, while still (hopefully) having decent-ish greenfield migrations.
- A tag cloud view (needs to be a bit more flexible.)
- Filtering the archive by tags (Easy-ish! yay! may have some performance issues with larger databases)
- Dockerized if you're into that sort of thing
- An Atom feed at `/feed.atom`, scoped to whichever blog matches the request's host

Things that I'm hoping to work on soon:
- Styling

Things that I'm hoping to work on eventually:
- Blog post editing features
- Blog configuration code (not important to me because legacy schema)
- Opengraph support for Twitter/Facebook cards

# License

Please consider this "proprietary" for now, but if you're interested
in leveraging this code for your own projects please file an [issue](https://github.com/JasonTrue/ex_jagaimo_blog/issues)

I'm probably open to converting this to a MIT or similar license but I'm only
likely to do that if a couple of people show interest in the code.

Most of the social media icons are from [Font Awesome Free](https://fontawesome.com/license/free) (CC BY 4.0).

# Running

If you want full text search, you'll need to run a copy of Meilisearch (open-source edition) that
your server can reach.

For local development, you can start a server with this step in bash if you have docker:

```bash
./bin/run-meilisearch
```

If you set a `MEILI_MASTER_KEY`, make sure you have these environment variables set appropriately
before running ExJagaimoBlog. In my own environment I use [mise](https://mise.jdx.dev/) to manage
this: `mise.toml` sets the non-secret `MEILI_URL` default, and a gitignored `mise.local.toml`
holds the actual `MEILI_MASTER_KEY`:

```toml
# mise.local.toml (not committed)
[env]
MEILI_MASTER_KEY = "<use a good strong key>" # optional for local development
```

Starting Meilisearch only gets you a running, empty server — it doesn't create the `posts` index or
index any posts. The first time you point ExJagaimoBlog at a fresh Meilisearch instance (or
whenever you want to rebuild the index from scratch), run this once from an `iex -S mix` session:

```elixir
ExJagaimoBlog.Search.create_post_index()
ExJagaimoBlog.Search.reindex_posts()
```

Until you do, search requests will fail (Meilisearch returns `index_not_found`), which
ExJagaimoBlog shows as "Search is temporarily unavailable" rather than an error page. New posts,
and edits/deletes of existing ones, are kept in sync with the index automatically after that
(see `ExJagaimoBlog.Search`) — this manual step is only needed once per Meilisearch instance/volume.

To start your Phoenix server:

  * Install dependencies with `mix deps.get`
  * Create and migrate your database with `mix ecto.setup`
  * Install the esbuild/tailwind binaries with `mix assets.setup`
  * Start Phoenix endpoint with `mix phx.server`

Now you can visit [`localhost:4000`](http://localhost:4000) from your browser.

This won't get you very far though; you'll need to create at least one Blog record
for the app to be of any use. (The ExJagaimoBlog context doesn't yet help for that very much)

# Deploying

Yikes I'm gonna have to write this soon.

If you're putting a reverse proxy and/or CDN in front of JagaimoBlog, see
[docs/nginx.md](docs/nginx.md) for recommended nginx configuration and
[docs/cloudfront.md](docs/cloudfront.md) for setting up CloudFront.

## Email

In production (`MIX_ENV=prod`), account confirmation, password reset, and magic link login
emails are sent via `Swoosh.Adapters.SMTP`, configured entirely from environment variables:

- `SMTP_RELAY` (required) — the SMTP host, e.g. `email-smtp.us-west-2.amazonaws.com`
- `SMTP_USERNAME` / `SMTP_PASSWORD` — SMTP auth credentials
- `SMTP_PORT` — defaults to `587`
- `STARTTLS` — `"true"` or `"false"`, defaults to `"false"`. Controls whether the connection
  upgrades to TLS via STARTTLS (`tls: :always`) or not (`tls: :never`). This is distinct from
  implicit/upfront TLS, which this adapter doesn't use — port 587 (the common submission port,
  including AWS SES's) expects a plaintext connection followed by a STARTTLS upgrade, not TLS
  from the first byte. Set this to `"true"` for any relay that requires STARTTLS on this port.

  When enabled, this also sets `tls_options` with an explicit `cacerts`/`verify: :verify_peer`/
  `server_name_indication`. `gen_smtp`'s own default `tls_options` is just a TLS version list
  with no certificate verification configured at all, which recent OTP releases reject outright
  (`:ssl` now defaults client connections to `verify: :verify_peer`, and with no CA store
  supplied that's an incompatible option combination, failing before any handshake is even
  attempted) — this surfaces as a generic `{:tls_failed, ...}` error regardless of whether the
  relay's TLS setup is actually fine. See `Swoosh.Adapters.SMTP`'s moduledoc for the same fix.

Links in these emails (confirmation, magic link login, email update) point at the active
blog's canonical host (`Blog.host`) when one was resolved for the request, even if the request
itself arrived on an alias/test host that maps to that blog via `domain_opts`' `optional_suffixes`.
If no blog was resolved, they fall back to the current request's own host. The scheme is always
https, unless the request's own host is a localtest deployment (`domain_opts`' `host_suffix`,
e.g. local dev/test running over plain http), in which case the request's own scheme/port are
kept since there's no TLS available there. See `ExJagaimoBlogWeb.Helpers.BlogHelper.email_uri/1`.

## Admin pages

`/admin` links to the site settings and two dashboards. Only users with `is_admin: true` can
open any of them.

- `/admin/dashboard` -- Phoenix LiveDashboard: metrics, processes, and request logs.
- `/admin/oban` -- Oban Web: background jobs, which can be retried, cancelled, or deleted there.
  Opens view-only in readonly mode.

## AI summaries

Published posts without their own summary can get a social card description written by Claude.
The system-wide `summary_provider` setting at `/admin/settings` chooses how, and takes effect
without a restart:

- `none` (default) -- off; the card shows the start of the post.
- `anthropic` -- the Claude API directly. Needs `JAGAIMOBLOG_ANTHROPIC_API_KEY`, named so that other tools don't pick it up.
- `aws` -- [Claude Platform on AWS](https://platform.claude.com/docs/en/build-with-claude/claude-platform-on-aws)
  (not Amazon Bedrock), signed with the host's own AWS credentials. Needs
  `ANTHROPIC_AWS_WORKSPACE_ID`, plus `ANTHROPIC_AWS_REGION` if the workspace isn't in `us-west-2`.

A provider can only be selected once its variables are set. Summaries are generated in the
background when a post is saved or published, never for autosaves, and only when its title or
text has changed. They're written in the author's voice, so the author's name and biography are
sent along with the post and its dates. The author's own summary always wins. See `ExJagaimoBlog.Summaries`.

To queue summaries for existing published posts that don't have one, run this in the live app.
It sends each post's title and text to the selected provider, so try a few first:

```
bin/ex_jagaimo_blog rpc 'IO.inspect(ExJagaimoBlog.Summaries.enqueue_missing(limit: 10))'
bin/ex_jagaimo_blog rpc 'IO.inspect(ExJagaimoBlog.Summaries.enqueue_missing())'
```

To cancel the ones still waiting:

```
bin/ex_jagaimo_blog rpc 'import Ecto.Query; IO.inspect(Oban.cancel_all_jobs(from j in Oban.Job, where: j.queue == "summaries"))'
```

## Image uploads

`SECRETS_ENCRYPTION_KEY` (required in production) — a base64-encoded 32-byte key used to
encrypt at rest any sensitive field stored via `ExJagaimoBlog.Crypto`, currently just the
per-blog S3 secret access key. Generate one with:

```
mix run -e 'IO.puts(:crypto.strong_rand_bytes(32) |> Base.encode64())'
```

The system-wide `image_upload_provider` setting (`"none"` or `"s3"`) is admin-editable at
`/admin/settings` (see `ExJagaimoBlog.Settings`); only users with `is_admin: true` can reach
this page. Each `Blog` can separately configure its S3 connection (bucket name, region, auth
mode — `instance_profile` or `explicit_keys` — and, for `explicit_keys`, an access key id and
secret) from its own edit form, reusing the existing `image_cdn_url_pattern` field as the
canonical URL for serving uploaded images.

### Uploading

`ExJagaimoBlogWeb.ImageUploadLive` is the shared upload component (file picker, drag-and-drop,
or clipboard paste, plus an alt text field), embedded via `live_render/3` into the blog edit
page (favicon/hero) and the account settings page (one per blog a user is an author of,
for their `author_bio` image). It uploads directly to S3 from the browser using short-lived
credentials vended by `ExJagaimoBlog.Images.Sts`:

- `instance_profile` blogs get `sts:AssumeRole` against a purpose-built IAM role
  (`IMAGES_UPLOAD_ROLE_ARN`) with a session policy scoping the credentials to exactly the
  computed upload key.
- `explicit_keys` blogs get `sts:GetSessionToken` using that blog's own keys instead, since an
  arbitrary external IAM user can't be added to that role's trust policy. Those credentials
  carry whatever permissions that IAM user's own policy already grants -- there's no way to
  narrow them further. This is a known, accepted limitation of `explicit_keys` mode.

Images are recorded in `images` (`ExJagaimoBlog.Images`) and stored at
`uploads/${user_id}/${blog_id}/${type}/${slug_or_uuid}` -- the owning Post/Gallery's slug when
one already exists, otherwise a generated uuid (renaming once a slug exists later is a
follow-up, not yet implemented). Gallery multi-upload and TipTap post-embedding are follow-up
phases, not yet implemented. Blog-wide theming (`theme`) isn't a supported upload type yet
either -- it's likely to need gallery-like multi-image handling rather than the single-image
flow the other types use, so it's deferred to be designed alongside galleries instead of being
wired up as single-image now.
