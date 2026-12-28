FROM hexpm/elixir:1.20.5-erlang-29.2.1-alpine-3.25.1 AS app_builder

ARG TARGETARCH

# Set environment variables for building the application
ENV MIX_ENV=prod \
    LANG=C.UTF-8

# Install hex and rebar
RUN mix local.hex --force && \
    mix local.rebar --force

# Create the application build directory
RUN mkdir /app
WORKDIR /app
RUN apk add --update --virtual build-deps make g++ git curl

# Erlang/OTP's :ssl client currently fails to validate github.com's current
# certificate chain (a newer Let's Encrypt ECDSA hierarchy trips a
# path-length check -- unrelated to this repo), so `mix assets.setup` can't
# download the Tailwind binary itself. Pre-fetch it with curl (a different
# TLS stack, unaffected) to the exact path Tailwind expects, so its
# installer finds it already present and skips the download.
RUN case "$TARGETARCH" in \
      amd64) TW_TARGET=linux-x64-musl ;; \
      arm64) TW_TARGET=linux-arm64-musl ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" && exit 1 ;; \
    esac && \
    mkdir -p _build && \
    curl -fL -o "_build/tailwind-${TW_TARGET}-4.3.5" \
      "https://github.com/tailwindlabs/tailwindcss/releases/download/v4.3.5/tailwindcss-${TW_TARGET}" && \
    chmod +x "_build/tailwind-${TW_TARGET}-4.3.5"

COPY . ./
RUN mix deps.get
RUN mix assets.setup && mix assets.deploy
RUN mix release

# ---- Application Stage ----
FROM alpine:3.25.1 AS jagaimoblog

ENV LANG=C.UTF-8

RUN apk add --update --virtual openssl ncurses-libs libstdc++ libgcc

# Copy over the build artifact from the previous step and create a non root user
RUN adduser -h /home/jagaimo -D jagaimo
WORKDIR /home/jagaimo
COPY --from=app_builder --chown=jagaimo /app/_build/prod/rel/ex_jagaimo_blog .
USER jagaimo

# Set the default entry point.
# In almost all cases we'll want to run the Elixir release, when starting the container
# and it's more convenient to run the app like this:
#
# docker run --network iml_private -e DATABASE_URL="ecto://postgres:password@jagaimob-db/ex_jagaimo_blog_prod" \
#   -e SECRET_KEY_BASE=exampe -e SECRET_LIVEVIEW_SALT=example -e GOOGLE_OAUTH_CLIENT_ID=example \
#   -e GOOGLE_OAUTH_CLIENT_SECRET=example -e GOOGLE_OAUTH_REDIRECT_URI=https://example.com/ \
#   ex_jagaimo_blog start
#
# than it is to type every element of the path to the release executable
# before the "start" argument.
#
# Or to run migrations:
# docker run --network iml_private -e DATABASE_URL="ecto://postgres:password@ex_jagaimo_blog-db/ex_jagaimo_blog_prod" \
#   -e SECRET_KEY_BASE=example -e SECRET_LIVEVIEW_SALT=example -e GOOGLE_OAUTH_CLIENT_ID=example \
#   -e GOOGLE_OAUTH_CLIENT_SECRET=example -e GOOGLE_OAUTH_REDIRECT_URI=https://example.com/ \
#   ex_jagaimo_blog eval "ex_jagaimo_blog.Release.migrate"
#
# If you want to run, say, a shell, invoke docker run with --entrypoint /bin/sh/

ENTRYPOINT ["./bin/ex_jagaimo_blog"]
