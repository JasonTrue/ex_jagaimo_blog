# Setting up CloudFront in front of JagaimoBlog

This covers putting an AWS CloudFront distribution in front of a JagaimoBlog deployment
(origin can be the app directly, or nginx -- see [nginx.md](nginx.md) -- in front of
it). It's based on the distributions actually serving blog.jagaimo.com and
moriawase.com.

## Origin and behavior settings

- **Origin protocol policy:** whatever matches your origin. If your origin terminates
  its own TLS, use HTTPS-only; a plain HTTP origin behind a private network/VPN is also
  fine.
- **Viewer protocol policy:** `redirect-to-https`.
- **Allowed methods:** all of `GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE`. JagaimoBlog's
  admin forms and any future API use more than `GET`/`HEAD`, so restricting this to
  `GET, HEAD` will break those even though the public blog pages would still load.
- **Forward cookies:** `All`. Phoenix sessions (login, CSRF tokens) ride on cookies;
  forwarding none or a subset breaks login.
- **Forward query strings:** `Yes`. LiveView's websocket connection URL carries a
  `vsn` parameter and session token in the query string.
- **Forward headers:** at minimum `Host` -- JagaimoBlog resolves which `Blog` to serve
  by the request's `Host` header, so CloudFront has to pass through the original
  hostname (not its own). Add `Accept`/`Accept-Language` if you want correct
  content-negotiation/language behavior to reach the app.
- **Alternate domain names (aliases) + ACM certificate:** set these to whatever
  hostnames your `Blog.host` values actually are, with a certificate covering them.

No special cache behavior or path pattern is needed for `/live/websocket` --
it's handled by this same default behavior.

## WebSocket support

CloudFront passes `Upgrade`/`Connection` headers through automatically; a `101
Switching Protocols` response for `/live/websocket` is not cached, so no special
cache-policy configuration is required there regardless of your default TTL
settings. In practice, if a LiveView page's websocket fails to connect through
CloudFront, the actual bug is almost always on the origin side, not CloudFront's:
nginx drops the `Connection` header on `proxy_pass` by default unless configured
not to (see [nginx.md](nginx.md)), which produces the exact same symptom.

To tell the two apart, test the handshake directly against your origin, bypassing
CloudFront entirely:

```
curl -i --http1.1 \
  -H "Connection: Upgrade" -H "Upgrade: websocket" \
  -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==" \
  "http://your-origin-host/live/websocket?vsn=2.0.0"
```

A `400` with `'connection' header must contain 'upgrade', got []` here means the
origin isn't forwarding the header -- fix nginx, not CloudFront. If this direct
request succeeds (`101 Switching Protocols`) but the same request through your
CloudFront domain still fails, then it's worth re-checking the allowed-methods and
forwarded-headers settings above.
