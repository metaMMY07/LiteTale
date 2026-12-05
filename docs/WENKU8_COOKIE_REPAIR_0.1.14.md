# Wenku8 cookie matching repair (0.1.14)

## Bug

The persistent store previously saved both host-only cookies and `Domain`
cookies as plain domain strings. Loading then rewrote every `wenku8.net`
subdomain to `www.wenku8.net` and queried only that exact database key. A cookie
set with `Domain=wenku8.net` was therefore stored under `wenku8.net` and missed
on a `www.wenku8.net` request. Reconstructing the outgoing cookies from only
name/value also meant that path, secure, and expiration scope was not enforced.

## Repair

- New host-only cookies are stored under the exact lowercase response host,
  without a prefix. New cookies with a `Domain` attribute are stored under a
  lowercase key with a leading dot, such as `.wenku8.net`. `cookie 0.18.1`
  documents that `Cookie::domain()` strips one leading dot; the prefix is
  therefore added by the store after checking that the response host is equal
  to or a label-boundary subdomain of the supplied domain.
- A request looks up its exact host key and marked Domain keys for its host and
  ancestor domains. Domain matching is case-insensitive and requires a label
  boundary, so `notwenku8.net` does not match `.wenku8.net`.
- Rows are filtered by RFC-style path boundary, HTTPS for `Secure` cookies, and
  expiration. `Max-Age` takes precedence over `Expires`; a cookie whose expiry
  is at or before the current time is not sent. When `Path` is absent or
  invalid, the request URL's default path is stored.
- **Legacy compatibility is deliberately exact-host only.** Before this repair,
  the schema stored both host-only and Domain cookies as unprefixed strings, so
  a legacy row such as `wenku8.net` cannot prove that it was set with
  `Domain=wenku8.net`. Unprefixed rows are consequently treated as host-only;
  they still work on their exact host but are not widened to child hosts. A
  fresh response can replace such a row with an explicitly marked Domain
  cookie. This avoids leaking a legacy host-only value across hosts without a
  schema migration or access to cookie/account values.

The change does not modify the database schema, delete or rewrite existing
rows, alter the HTTPS Wenku8 host validation, or copy browser cookies into the
Rust store. It does not change client verification or the source of CF 403
responses; passing these local matching tests is not evidence that a CF 403 has
been restored.

## Checks

The cookie-store unit tests cover the cookie crate's domain normalization,
Domain parent/subdomain matching, host-only scope, suffix boundaries, path
boundaries, Secure filtering, expiry filtering, unrelated Domain rejection,
default-path handling, and conservative legacy-row behavior. Test values are
fixtures only; no real cookie, account data, or persisted user cookie was read
or printed during this repair.
