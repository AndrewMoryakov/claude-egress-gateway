# Setup

## Prerequisites

- Windows 10/11 with the **OpenSSH Client** feature (`ssh.exe` under
  `System32\OpenSSH`).
- A VPS running **pxpipe** bound to loopback (`RemotePort`, default 47821). See
  the [pxpipe](https://github.com/teamchong/pxpipe) README.
- SSH access to that VPS (key in `~/.ssh`).
- A **forward proxy** whose exit IP the provider allows (Clash, WireGuard, any
  SOCKS/HTTP proxy). Optional if the provider does not block your IP.
- The CLIs you want to run: [Claude Code](https://github.com/anthropics/claude-code)
  and/or [Codex](https://github.com/openai/codex).

## 1. Configure

```powershell
Copy-Item config.example.psd1 config.psd1
notepad config.psd1   # fill in Gateway.SshTarget, ports, EgressProxy.Url
```

`config.psd1` is gitignored. Every host/port/endpoint lives here - the scripts
hold no addresses.

## 2. Bring up the tunnel

```powershell
Import-Module .\ClaudeEgressGateway.psm1
Install-EgressTunnel      # self-healing scheduled task (AtStartup + 5-min repeat)
```

## 3. Verify before wiring the CLIs

```powershell
Test-EgressGateway
```

You want all checks green: tunnel listening, gateway answering, exit IP changed,
provider probe not 403.

## 4. Install the wrappers

```powershell
Register-EgressWrapper    # adds claude-egress / codex-egress to your profile
```

Open a new shell:

```powershell
claude-egress             # = claude, launched through egress + gateway
```

### Codex

Claude Code takes its base URL from an env var, so `codex-egress` works out of
the box for the proxy part. Codex reads its base URL from `~/.codex/config.toml`;
set it once:

```toml
[model_providers.gateway]
name = "gateway"
base_url = "http://127.0.0.1:47822/backend-api/codex"   # match Gateway.LocalPort

[profiles.gateway]
model_provider = "gateway"
```

Then `codex-egress` runs Codex with the forward proxy set and this provider
selected.

## Profiles: 5.1 vs 7

Windows PowerShell 5.1 and PowerShell 7 read **different** profile files.
`Register-EgressWrapper` writes the profile of whichever PowerShell you run it
from (`$PROFILE.CurrentUserAllHosts`). Run it from each PowerShell you actually
use the CLIs in.
