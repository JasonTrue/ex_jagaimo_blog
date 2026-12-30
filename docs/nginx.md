# Nginx configuration recommendations

If you put nginx in front of JagaimoBlog as a reverse proxy (rather than exposing
the Phoenix endpoint directly), these are the directives that matter. They're based
on the production config used by [jagahost](https://github.com/JasonTrue/jagahost-config),
the infrastructure repo that runs blog.jagaimo.com and moriawase.com.

## Minimal working config

```nginx
upstream jagablog {
  server 127.0.0.1:4000; # or wherever your app actually listens
}

# Phoenix LiveView's /live/websocket endpoint needs its client's Upgrade
# request to actually reach the app -- nginx's proxy_pass strips the
# Connection header by default (it manages its own upstream keepalive
# connections), which otherwise makes Cowboy reject the handshake with
# "'connection' header must contain 'upgrade', got []". $http_upgrade is
# only set on a real upgrade request, so this map keeps ordinary HTTP
# requests on a normal (non-upgrade) Connection value.
map $http_upgrade $connection_upgrade {
  default upgrade;
  ''      close;
}

server {
  listen 80;
  server_name blog.example.com;

  location / {
    proxy_pass http://jagablog;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $connection_upgrade;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header Host $http_host;
    proxy_redirect off;
  }

  client_max_body_size 4G; # raise this if image uploads are enabled
  keepalive_timeout 10;
}
```

## Why each piece matters

- **`proxy_http_version 1.1` + the `Upgrade`/`Connection` headers.** This is the one
  that's easy to miss and silent until you actually try to use a LiveView page: without
  it, nginx proxies ordinary HTTP requests fine, but every `/live/websocket` handshake
  fails with a 400 and Cowboy's `'connection' header must contain 'upgrade', got []`
  error. If you're also running a CDN in front of nginx (see
  [cloudfront.md](cloudfront.md)), test the handshake against your origin directly,
  bypassing the CDN, before assuming the CDN is at fault -- this exact failure mode
  looks identical whether the header gets dropped by the CDN or by nginx.
- **`proxy_set_header Host $http_host`.** JagaimoBlog resolves which `Blog` to serve
  from the request's `Host` header (see `ExJagaimoBlogWeb.Helpers.BlogHelper`), so this
  has to be the original client-facing hostname, not nginx's own idea of the upstream
  host.
- **`proxy_set_header X-Forwarded-For`.** Needed for anything that logs or rate-limits
  by client IP.
- **`client_max_body_size`.** The default (1M) is too small once image uploads are
  enabled; raise it to whatever ceiling you're comfortable with.

## Serving static assets directly

jagahost's actual config serves a static mirror of each blog's rendered pages
straight from disk when present, and only falls through to the app otherwise:

```nginx
location / {
  try_files $uri/index.html $uri @jagablog;
}

location @jagablog {
  proxy_pass http://jagablog;
  # ...same proxy_* directives as above...
}
```

This is an optional optimization specific to jagahost's setup (a separate static-site
generator populates those files) -- skip it and just proxy everything to the app if you
don't have an equivalent.
