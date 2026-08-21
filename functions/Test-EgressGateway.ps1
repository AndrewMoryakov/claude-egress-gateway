<#
.SYNOPSIS
    Verifies the whole chain end to end and prints a readable report.
.DESCRIPTION
    Checks each independent link so a failure points at one layer, not "it broke":
      * the SSH tunnel is actually LISTENing on the local port;
      * the gateway (pxpipe) answers through the tunnel;
      * the egress proxy really changes the exit IP (proxied IP != direct IP,
        and equals ExpectedExitIp if you set one);
      * the provider probe returns something other than the IP-block 403 once
        egress is in place.
    Returns a structured object; add -Quiet to suppress the printout.
.EXAMPLE
    Test-EgressGateway
#>
function Test-EgressGateway {
    [CmdletBinding()]
    param([object]$Config, [switch]$Quiet)

    if (-not $Config) { $Config = Get-EgressConfig }
    $gw    = $Config.Gateway
    $px    = $Config.EgressProxy
    $vf    = $Config.Verify

    $checks = New-Object System.Collections.Generic.List[object]
    function Add-Check($label, $ok, $detail) {
        $checks.Add([pscustomobject]@{ Check = $label; Ok = [bool]$ok; Detail = "$detail" })
    }

    # curl.exe returns an ARRAY of lines; -join before any -match, or $Matches
    # stays empty and downstream indexing throws. (Hard-won: see TROUBLESHOOTING.)
    function Invoke-Curl([string[]]$CurlArgs) {
        $out = & curl.exe @CurlArgs 2>$null
        return (($out | Out-String)).Trim()
    }

    # 1. tunnel LISTENing
    $listen = Get-NetTCPConnection -State Listen -LocalPort $gw.LocalPort -ErrorAction SilentlyContinue
    Add-Check "tunnel :$($gw.LocalPort) LISTEN" ([bool]$listen) $(if ($listen) { "up" } else { "not listening - run Install-EgressTunnel" })

    # 2. gateway answers through the tunnel. A running pxpipe replies to an
    #    unauthenticated POST with an auth error - that proves the transport,
    #    without needing a real API key. Bypass any ambient proxy for localhost.
    if ($listen) {
        $base = $Config.Providers.Anthropic.BaseUrl
        $body = Invoke-Curl @('-s', '--noproxy', '*', '--max-time', '10',
            '-X', 'POST', '-H', 'content-type: application/json', '-d', '{}',
            "$base/v1/messages")
        $ok = $body -match 'authentication_error|x-api-key|api key'
        Add-Check "gateway answers via tunnel" $ok $(if ($ok) { "pxpipe alive" } else { "no gateway response: $body" })
    }

    # 3. egress proxy changes the exit IP
    if ($px.Url) {
        $direct  = Invoke-Curl @('-s', '--noproxy', '*', '--max-time', '10', $vf.IpEchoUrl)
        $proxied = Invoke-Curl @('-s', '-x', $px.Url, '--max-time', '15', $vf.IpEchoUrl)
        $changed = ($proxied -and $proxied -ne $direct)
        $detail  = "direct=$direct proxied=$proxied"
        if ($vf.ExpectedExitIp) {
            $changed = ($proxied -eq $vf.ExpectedExitIp)
            $detail  = "$detail expected=$($vf.ExpectedExitIp)"
        }
        Add-Check "egress proxy changes exit IP" $changed $detail
    }

    # 4. provider probe not blocked. From a blocked network a direct call is 403;
    #    through egress it should be a normal 4xx (401/400/404) instead.
    if ($px.Url -and $vf.ProviderProbe) {
        $code = Invoke-Curl @('-s', '-o', 'NUL', '-w', '%{http_code}', '-x', $px.Url,
            '--max-time', '15', '-X', 'POST', $vf.ProviderProbe)
        $ok = ($code -and $code -ne '403' -and $code -ne '000')
        Add-Check "provider not IP-blocked via egress" $ok "HTTP $code (403 = still blocked, 000 = no route)"
    }

    $allOk = -not ($checks | Where-Object { -not $_.Ok })

    if (-not $Quiet) {
        Write-Host "`n=== egress gateway ($($gw.SshTarget)) ===" -ForegroundColor Cyan
        foreach ($c in $checks) {
            $mark  = if ($c.Ok) { '  OK  ' } else { ' FAIL ' }
            $color = if ($c.Ok) { 'Green' } else { 'Red' }
            Write-Host $mark -NoNewline -ForegroundColor $color
            Write-Host " $($c.Check)" -NoNewline
            if ($c.Detail) { Write-Host "  - $($c.Detail)" -ForegroundColor DarkGray } else { Write-Host '' }
        }
    }

    [pscustomobject]@{ Ok = $allOk; Checks = $checks }
}
