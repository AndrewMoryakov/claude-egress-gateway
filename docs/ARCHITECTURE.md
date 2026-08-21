# Architecture

The problem: your machine's real egress IP is refused by the provider. A direct
call to `api.anthropic.com` (or `chatgpt.com`) returns **HTTP 403 from the CDN,
keyed on the source IP** - not an auth error, not a geo page, a hard block on the
address your ISP/network hands you.

The fix has **two independent layers**. You can run either alone; together they
are what this repo automates.

```mermaid
flowchart LR
    subgraph M["Your machine (blocked IP)"]
        CLI["Claude Code / Codex CLI"]
        T["SSH tunnel :LocalPort"]
    end
    P["Forward proxy\n(unblocked exit IP)"]
    subgraph V["Your VPS"]
        GW["pxpipe gateway :RemotePort"]
    end
    API["Provider API"]

    CLI -- "ANTHROPIC_BASE_URL = 127.0.0.1:LocalPort" --> T
    T -- "SSH -L" --> GW
    GW --> API
    CLI -- "HTTP_PROXY (other traffic)" --> P
    P --> API
```

## Layer 1 - egress proxy (unblocked exit IP)

A **forward proxy** that speaks HTTP `CONNECT` and whose exit IP the provider
does *not* block: Clash/mihomo in TUN or mixed mode, a WireGuard-backed local
proxy, a plain SOCKS5/HTTP proxy - anything. The CLI's `HTTP_PROXY`/`HTTPS_PROXY`
point at it, so outbound HTTPS leaves from an allowed address.

## Layer 2 - API gateway (pxpipe over SSH)

[pxpipe](https://github.com/teamchong/pxpipe) is a small **reverse proxy / API
gateway** for provider APIs (`/v1/messages`, `/backend-api/codex/*`). It runs on
a VPS, bound to loopback, and you reach it through an SSH tunnel:

```
ssh -N -L <LocalPort>:127.0.0.1:<RemotePort> <vps>
```

The CLI then points its base URL at `http://127.0.0.1:<LocalPort>`. The gateway
can also inject server-side provider keys and normalise models, so the machine
itself never holds a key.

## Why both, and how they divide traffic

- **API calls** go to the gateway via the tunnel. `127.0.0.1` is in `NO_PROXY`,
  so these do *not* go through the forward proxy.
- **Everything else** the CLI does (telemetry, update checks, anything not the
  base URL) goes out through the forward proxy's unblocked IP.

## The one mistake that breaks everything

`HTTP_PROXY` must point at the **forward proxy** (layer 1). pxpipe is a *reverse*
proxy - it cannot service `CONNECT`. Point `HTTP_PROXY` at the gateway and every
HTTP client on the machine (the CLI, `npm`, `git`, `curl`) starts sending it
`CONNECT` and gets a dropped connection. Diagnostic tell: `curl -x
http://127.0.0.1:<LocalPort> https://...` returns `000`, while `curl
http://127.0.0.1:<LocalPort>/healthz` returns `200`. See TROUBLESHOOTING.md.
