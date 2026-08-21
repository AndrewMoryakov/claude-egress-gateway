<#
.SYNOPSIS
    Runs a child command with the egress + gateway environment set, then restores.
.DESCRIPTION
    Sets, for the duration of the child process only:
      * HTTP_PROXY / HTTPS_PROXY / ALL_PROXY -> the FORWARD proxy (unblocked exit);
      * NO_PROXY / no_proxy                  -> so the local gateway is not proxied;
      * the provider base-URL env (e.g. ANTHROPIC_BASE_URL) -> the gateway tunnel.
    Everything is restored in a finally block, so a crash cannot leave the machine
    with a stale HTTP_PROXY (which is exactly what once broke every HTTP client on
    the box). This is the safe, single-source way to launch the CLIs.
.PARAMETER Provider
    Which entry from Providers to export the base URL for (default Anthropic).
.PARAMETER Command
    The executable to run (e.g. 'claude', 'codex').
.PARAMETER Arguments
    Arguments passed to that executable.
.EXAMPLE
    Invoke-WithEgress -Command claude
.EXAMPLE
    Invoke-WithEgress -Provider OpenAICodex -Command codex -Arguments 'exec','hi'
#>
function Invoke-WithEgress {
    [CmdletBinding()]
    param(
        [string]$Provider = 'Anthropic',
        [Parameter(Mandatory)][string]$Command,
        [string[]]$Arguments,
        [object]$Config
    )

    if (-not $Config) { $Config = Get-EgressConfig }
    $px   = $Config.EgressProxy
    $prov = $Config.Providers[$Provider]
    if (-not $prov) { throw "Unknown provider '$Provider'. Known: $($Config.Providers.Keys -join ', ')." }

    # Snapshot only the vars we touch, so we restore exactly (including "was unset").
    $names = @('HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY','http_proxy','https_proxy','all_proxy','no_proxy')
    if ($prov.Env) { $names += $prov.Env }
    $saved = @{}
    foreach ($n in $names) { $saved[$n] = [Environment]::GetEnvironmentVariable($n, 'Process') }

    try {
        if ($px.Url) {
            foreach ($n in 'HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','http_proxy','https_proxy','all_proxy') {
                Set-Item -Path "Env:$n" -Value $px.Url
            }
            # NO_PROXY is mandatory: without it the request to the local gateway
            # tunnel would itself be sent into the forward proxy and hang.
            foreach ($n in 'NO_PROXY','no_proxy') { Set-Item -Path "Env:$n" -Value $px.NoProxy }
        }
        if ($prov.Env -and $prov.BaseUrl) { Set-Item -Path "Env:$($prov.Env)" -Value $prov.BaseUrl }

        & $Command @Arguments
    }
    finally {
        foreach ($n in $names) {
            if ($null -eq $saved[$n]) { Remove-Item -Path "Env:$n" -ErrorAction SilentlyContinue }
            else { Set-Item -Path "Env:$n" -Value $saved[$n] }
        }
    }
}
