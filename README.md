# claude-egress-gateway

[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207-5391FE?logo=powershell&logoColor=white)](https://learn.microsoft.com/powershell/)
[![Platform](https://img.shields.io/badge/platform-Windows-0078D6?logo=windows&logoColor=white)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Config-driven](https://img.shields.io/badge/config-driven-informational)](config.example.psd1)

Run provider CLIs - **[Claude Code](https://github.com/anthropics/claude-code)**,
**[Codex](https://github.com/openai/codex)** - from a machine whose egress IP the
provider blocks.

If a direct call to `api.anthropic.com` from your network returns **HTTP 403 keyed
on your IP**, this repo gives you a reproducible, config-driven way to get the CLIs
working again: route outbound traffic through an unblocked exit, and reach the API
through an SSH-tunnelled gateway on your own VPS. Nothing here is hardcoded - every
host, port, and endpoint is in one config file.

> This is personal ops tooling. It does not defeat authentication or access you are
> not entitled to; it changes which IP your own authenticated traffic exits from.

## How it works

Two independent layers (use either alone, or both):

1. **Egress** - a forward proxy (Clash, WireGuard, any SOCKS/HTTP proxy) whose exit
   IP the provider allows. Your `HTTP_PROXY` points here.
2. **Gateway** - [pxpipe](https://github.com/teamchong/pxpipe), a reverse-proxy API
   gateway on your VPS, reached over an SSH tunnel. The CLI's base URL points at the
   local tunnel port; the gateway can also hold the provider key so the client never
   does.

```mermaid
flowchart LR
    CLI["Claude Code / Codex"]
    T["SSH tunnel\n127.0.0.1:LocalPort"]
    P["Forward proxy\n(unblocked exit IP)"]
    GW["pxpipe gateway\n(your VPS)"]
    API["Provider API"]

    CLI -- "base URL" --> T -- "SSH -L" --> GW --> API
    CLI -- "HTTP_PROXY" --> P --> API
```

Full picture and the one mistake that breaks everything: **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**.

## Quickstart

```powershell
# 1. configure (real values stay in gitignored config.psd1)
Copy-Item config.example.psd1 config.psd1
notepad config.psd1

# 2. load, tunnel, verify
Import-Module .\ClaudeEgressGateway.psm1
Install-EgressTunnel        # self-healing scheduled task
Test-EgressGateway          # all green before wiring the CLIs

# 3. wrappers -> new shell -> go
Register-EgressWrapper
claude-egress
```

Step-by-step (incl. Codex `config.toml`): **[docs/SETUP.md](docs/SETUP.md)**.

## Commands

| Command | What it does |
|---|---|
| `Get-EgressConfig` | Loads `config.psd1`, resolves provider URLs. |
| `Install-EgressTunnel` | Creates a self-healing scheduled task for the SSH tunnel (BatchMode, ConnectTimeout, AtStartup + 5-min repeat, S4U). |
| `Test-EgressGateway` | Checks tunnel LISTEN, gateway response, exit-IP change, provider probe. |
| `Invoke-WithEgress` | Runs a child command with the egress + gateway env set, restored in `finally`. |
| `Register-EgressWrapper` | Installs `claude-egress` / `codex-egress` into your PS profile. |

## Configuration

Everything lives in `config.psd1` (see [`config.example.psd1`](config.example.psd1)):

- `Gateway` - SSH target, key, remote/local ports, task name.
- `EgressProxy` - forward-proxy URL and `NO_PROXY`.
- `Providers` - which env var / base URL each CLI uses.
- `Verify` - IP-echo URL, optional expected exit IP, provider probe.

## Docs

- **[ARCHITECTURE.md](docs/ARCHITECTURE.md)** - the two layers, traffic split, the reverse-vs-forward-proxy trap.
- **[SETUP.md](docs/SETUP.md)** - full install, including Codex.
- **[TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)** - every symptom we hit and its exact cause.
- **[SECURITY.md](docs/SECURITY.md)** - keys on the gateway, loopback binding, proxy scoping.

## Requirements

Windows 10/11 with the OpenSSH Client feature, PowerShell 5.1 or 7, a VPS running
pxpipe, and (for blocked networks) a forward proxy with an allowed exit IP.

## License

MIT (c) Andrew Moryakov. See [LICENSE](LICENSE).
