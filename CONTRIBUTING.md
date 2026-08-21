# Contributing

Small, focused PRs welcome. This is an ops tool - correctness and clear failure
modes matter more than features.

## Ground rules

- **No hardcoded hosts, IPs, ports, or keys** in tracked files. Everything
  configurable lives in `config.example.psd1`; real values go in the gitignored
  `config.psd1`.
- **Scripts stay ASCII.** Non-ASCII in a `.ps1` requires a UTF-8 BOM to survive
  Windows PowerShell 5.1; keeping bodies ASCII sidesteps it.
- **Target both PowerShell 5.1 and 7.** Avoid 7-only syntax in shared functions.
- Do not set `ConfirmImpact = 'High'` on anything runnable remotely (it throws
  under non-interactive hosts).
- Treat `curl.exe` output as an array; join before matching.

## Testing a change

There is no mock provider. Verify against your own setup:

```powershell
Import-Module .\ClaudeEgressGateway.psm1 -Force
Test-EgressGateway
```

New checks should point at a single failing layer, not just report "broken".

## Scope

In scope: the egress + gateway plumbing, verification, reliability of the tunnel,
docs. Out of scope: anything specific to one provider's API surface (that belongs
in the gateway, e.g. pxpipe) and anything that bakes in a particular VPS or proxy
vendor.
