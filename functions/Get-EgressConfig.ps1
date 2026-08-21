<#
.SYNOPSIS
    Loads and validates config.psd1 (falling back to config.example.psd1).
.DESCRIPTION
    Reads the config next to the module, substitutes {LocalPort} placeholders in
    provider base URLs, and returns a plain object. Keeping "which VPS, which
    proxy, which ports" as data means the scripts carry no hardcoded addresses.
.PARAMETER Path
    Explicit config path. Defaults to config.psd1, then config.example.psd1.
#>
function Get-EgressConfig {
    [CmdletBinding()]
    param([string]$Path)

    if (-not $Path) {
        $root = Split-Path $PSScriptRoot -Parent
        foreach ($c in 'config.psd1', 'config.example.psd1') {
            $p = Join-Path $root $c
            if (Test-Path $p) { $Path = $p; break }
        }
    }
    if (-not $Path -or -not (Test-Path $Path)) {
        throw "No config found. Copy config.example.psd1 to config.psd1 and edit it."
    }

    $cfg = Import-PowerShellDataFile -Path $Path

    # Resolve {LocalPort} so the provider URLs stay single-sourced from Gateway.
    $localPort = $cfg.Gateway.LocalPort
    foreach ($name in @($cfg.Providers.Keys)) {
        $prov = $cfg.Providers[$name]
        if ($prov.BaseUrl) { $prov.BaseUrl = $prov.BaseUrl -replace '\{LocalPort\}', "$localPort" }
    }

    # Minimal sanity: the classic footgun is putting the gateway URL into the
    # forward-proxy slot. Catch the obvious case early.
    $proxy = $cfg.EgressProxy.Url
    if ($proxy -and $proxy -match ":$localPort(\b|/)") {
        Write-Warning "EgressProxy.Url points at the gateway tunnel port ($localPort). The egress proxy must be a FORWARD proxy, not the pxpipe gateway. See docs/TROUBLESHOOTING.md."
    }

    $cfg | Add-Member -NotePropertyName Path -NotePropertyValue $Path -Force -PassThru
}
