<#
    claude-egress-gateway - run provider CLIs (Claude Code, Codex) from a network
    whose egress IP the provider blocks, by combining an unblocked forward proxy
    with an SSH-tunnelled API gateway (pxpipe). Config-driven; no hardcoded hosts.

    Dot-sources the functions and exports the public commands.
#>

Get-ChildItem -Path (Join-Path $PSScriptRoot 'functions') -Filter '*.ps1' |
    ForEach-Object { . $_.FullName }

Export-ModuleMember -Function `
    Get-EgressConfig,
    Test-EgressGateway,
    Install-EgressTunnel,
    Invoke-WithEgress,
    Register-EgressWrapper
