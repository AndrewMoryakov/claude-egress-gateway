# Security notes

This tool moves your API traffic through machines you control. A few boundaries
are worth being deliberate about.

## Keep provider keys on the gateway, not the client

pxpipe can inject server-side provider keys, so the client machine needs no API
key at all. Prefer that: a laptop that never holds a key cannot leak one. If you
do set a key on the client, it is exported only into the child process by
`Invoke-WithEgress` and not persisted.

## The gateway must stay loopback-only (plus your tunnel)

pxpipe should bind to `127.0.0.1` on the VPS. Reaching it over SSH `-L` is the
access control. If you also front the pxpipe **dashboard** with a reverse proxy,
scope trust to the exact proxy address and require auth - a shared docker-network
gateway address means "every container on that network", not "local". (This is a
real footgun; the upstream trusted-proxy handling was tightened for exactly it.)

## Do not export the gateway as HTTP_PROXY

Beyond breaking clients (see TROUBLESHOOTING), pointing a system-wide/User-level
`HTTP_PROXY` at any single host silently reroutes *all* HTTP traffic through it.
Keep proxy settings process-scoped (what the wrappers do), never User/Machine.

## config.psd1 is secret-adjacent

It names your VPS, key path, and possibly your exit IP. It is gitignored. Do not
move real values into `config.example.psd1`. Key files stay in `~/.ssh` with
tight ACLs (see TROUBLESHOOTING).

## Scope the tunnel's SSH key

Use a dedicated key for the tunnel, restricted on the server side where possible
(`command=`, `permitopen=`, `restrict` in `authorized_keys`) so a leaked client
key cannot do more than open that one forward.

## Observability

`Test-EgressGateway` is a point check. For an always-on link, run it on a
schedule and alert on a state change (OK <-> FAIL) rather than on every poll, so
a real outage is loud and a healthy link is silent.
