# claude-egress-gateway configuration.
#
# Copy this file to config.psd1 and fill it in. config.psd1 is gitignored so your
# real hosts and keys never get committed. Nothing here is Claude- or provider-
# specific in a way you cannot change: every address, port, and endpoint is data.
#
# The whole scheme has two independent layers (see docs/ARCHITECTURE.md):
#   1. Egress  - an unblocked exit IP for outbound HTTPS (any HTTP/SOCKS proxy).
#   2. Gateway - a reverse-proxy / API gateway (pxpipe) on a VPS, reached over an
#                SSH tunnel, that the CLI points its base URL at.
# You can use either layer alone, or both together.

@{
    # --- Layer 2: the API gateway on your VPS -------------------------------
    # An SSH tunnel forwards a local port to the gateway's loopback port on the
    # VPS. The CLIs then talk to http://127.0.0.1:<LocalPort>.
    Gateway = @{
        # ssh destination for the tunnel. Anything your ~/.ssh/config understands.
        SshTarget  = 'root@your-vps.example.com'
        # Private key for that host (OpenSSH). Leave '' to use ssh defaults.
        SshKey     = '~/.ssh/id_ed25519'
        # Port the gateway (pxpipe) listens on, on the VPS loopback.
        RemotePort = 47821
        # Local port the tunnel exposes on this machine.
        LocalPort  = 47822
        # Name of the scheduled task Install-EgressTunnel creates.
        TaskName   = 'egress-gateway-tunnel'
    }

    # --- Layer 1: the unblocked egress proxy --------------------------------
    # A FORWARD proxy that can do HTTP CONNECT and whose exit IP is not blocked
    # by the provider. Clash/mihomo, a WireGuard-backed local proxy, a plain
    # SOCKS5 or HTTP proxy - anything works. This is NOT the gateway above:
    # putting the gateway URL here is the classic mistake (see TROUBLESHOOTING).
    EgressProxy = @{
        # http://host:port  or  socks5://host:port . Leave '' to skip layer 1.
        Url     = 'http://127.0.0.1:7897'
        # Hosts that must bypass the proxy. The local tunnel MUST be here, or the
        # request to the gateway would be sent into the proxy and hang.
        NoProxy = '127.0.0.1,localhost'
    }

    # --- What the CLIs point at ---------------------------------------------
    # {LocalPort} is substituted from Gateway.LocalPort by Get-EgressConfig.
    # If you only use layer 1 (no gateway), set these to the real provider URLs.
    Providers = @{
        # Claude Code: exported as ANTHROPIC_BASE_URL.
        Anthropic = @{
            Env     = 'ANTHROPIC_BASE_URL'
            BaseUrl = 'http://127.0.0.1:{LocalPort}'
        }
        # Codex CLI: written into ~/.codex/config.toml as a model provider base_url.
        # Register-EgressWrapper only exports env; the Codex base_url you set once
        # in config.toml. Kept here for documentation and Test-EgressGateway.
        OpenAICodex = @{
            Env     = ''
            BaseUrl = 'http://127.0.0.1:{LocalPort}/backend-api/codex'
        }
    }

    # --- Verification knobs --------------------------------------------------
    Verify = @{
        # A plain-text service that echoes the caller's public IP. Reached both
        # directly and through EgressProxy to prove traffic really exits elsewhere.
        IpEchoUrl      = 'https://api.ipify.org'
        # If set, Test-EgressGateway asserts the proxied exit IP equals this.
        # Leave '' to only assert "proxied IP differs from direct IP".
        ExpectedExitIp = ''
        # A provider URL that returns 403 from a blocked network but a normal
        # auth/4xx once egress is correct. Used to prove the block is bypassed.
        ProviderProbe  = 'https://api.anthropic.com/v1/messages'
    }
}
