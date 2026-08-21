# Troubleshooting

Symptoms and the specific cause behind each - most of these were paid for once.

## Every HTTP client suddenly fails with dropped connections

**Cause:** `HTTP_PROXY`/`HTTPS_PROXY` were pointed at the pxpipe gateway instead
of the forward proxy. pxpipe is a *reverse* proxy and cannot service `CONNECT`.

**Tell:** `curl -x http://127.0.0.1:<LocalPort> https://example.com` returns
`000`, but `curl http://127.0.0.1:<LocalPort>/healthz` returns `200`.

**Fix:** proxy vars point at the **forward proxy**; the gateway is reached via
`ANTHROPIC_BASE_URL` (a base URL, not a proxy). Use `Invoke-WithEgress` /
`claude-egress`, which set this correctly and never leak it (restored in
`finally`). Also make sure the bad values are not left in **User** environment
variables - process-level is what the wrappers use.

## The CLI works but the gateway request hangs

**Cause:** `NO_PROXY` does not include the loopback tunnel, so the request to
`127.0.0.1:<LocalPort>` gets sent into the forward proxy.

**Fix:** `EgressProxy.NoProxy = '127.0.0.1,localhost'` (already the default).

## `Test-EgressGateway` says the exit IP did not change

- Forward proxy is down, or `EgressProxy.Url` is wrong.
- Clash/mihomo is "connected" but TUN is not actually routing: on Windows its
  core must run under `NT AUTHORITY\SYSTEM` (Service Mode) to create the TUN
  adapter and routes - otherwise it silently passes traffic through untouched.
  Check the core process owner, not just "connected".

## The tunnel keeps dying / hundreds of ssh processes pile up

**Cause:** ssh without `BatchMode=yes` blocks on a hidden password prompt when a
key fails, and a re-launch loop stacks zombies.

**Fix:** `Install-EgressTunnel` already sets `BatchMode=yes` and `ConnectTimeout`.
If you rolled your own, add both. A "hung" tunnel is a process that forwards the
port (`-L`) but does **not** own it (the port is not in LISTEN under that PID) -
filter watchdogs by that, not by port number (a healthy tunnel matches the port).

## OpenSSH ignores the key ("Permissions are too open" or silent skip)

Windows key files with inherited/broad ACLs are refused. Tighten:

```powershell
icacls <key> /inheritance:r /grant:r "$env:USERNAME:R"
```

## `curl` parsing in scripts returns nothing / indexing errors

`curl.exe` returns an **array of lines**. With an array on the left of `-match`,
PowerShell filters instead of matching and `$Matches` stays empty, so
`$Matches[1]` throws. Join first: `($out | Out-String)`. The bundled scripts do
this already.

## Cyrillic/non-ASCII in a script breaks under PowerShell 5.1

Save `.ps1` as **UTF-8 with BOM**. Without the BOM, 5.1 reads it as ANSI and
mangles non-ASCII, causing parse errors. (This repo keeps script bodies ASCII to
avoid the issue; if you edit them, mind the encoding.)

## A remote-run script throws instead of prompting

`[CmdletBinding(ConfirmImpact = 'High')]` makes `ShouldProcess` **throw** under a
non-interactive host (e.g. `Invoke-Command`), because `$ConfirmPreference` is
`High` and there is no console to answer. Do not set `ConfirmImpact = 'High'` on
anything you run remotely.

## `403` on a bare `curl` to the provider is not always an IP block

`claude.ai`/`console.anthropic.com` return `403` to curl's default User-Agent as
bot protection; a browser UA gets `302`. Confirm a real IP block against the
**API** endpoint (`api.anthropic.com`), and compare direct vs. via-egress.
