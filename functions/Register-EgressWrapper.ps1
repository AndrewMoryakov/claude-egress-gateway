<#
.SYNOPSIS
    Installs convenience wrappers (claude-egress, codex-egress) into your PS profile.
.DESCRIPTION
    Appends a small, clearly-delimited block to $PROFILE that defines wrapper
    functions launching each CLI through Invoke-WithEgress. The block is fenced
    with markers so re-running replaces it in place instead of stacking copies.

    Note: Windows PowerShell 5.1 and PowerShell 7 read DIFFERENT profile files.
    Pass -AllHosts:$false to target only the current host's profile; by default
    this writes the CurrentUserAllHosts profile of whichever PowerShell runs it.
.EXAMPLE
    Register-EgressWrapper
#>
function Register-EgressWrapper {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([object]$Config, [string]$ProfilePath)

    if (-not $Config) { $Config = Get-EgressConfig }
    if (-not $ProfilePath) { $ProfilePath = $PROFILE.CurrentUserAllHosts }

    $modulePath = Split-Path $PSScriptRoot -Parent
    $begin = '# >>> claude-egress-gateway >>>'
    $end   = '# <<< claude-egress-gateway <<<'

    $block = @"
$begin
# Managed by Register-EgressWrapper - edits between the markers are overwritten.
Import-Module '$modulePath\ClaudeEgressGateway.psm1' -Force -ErrorAction SilentlyContinue
function claude-egress { Invoke-WithEgress -Provider Anthropic  -Command claude -Arguments `$args }
function codex-egress  { Invoke-WithEgress -Provider OpenAICodex -Command codex  -Arguments `$args }
$end
"@

    $dir = Split-Path $ProfilePath -Parent
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $current = if (Test-Path $ProfilePath) { Get-Content $ProfilePath -Raw } else { '' }

    # Replace an existing managed block, else append.
    $pattern = [regex]::Escape($begin) + '.*?' + [regex]::Escape($end)
    if ($current -match $pattern) {
        # Callback form: the replacement is taken literally, so $ and \ in the
        # block are not treated as regex substitutions.
        $new = [regex]::Replace($current, $pattern, { param($m) $block }, 'Singleline')
    } else {
        $new = if ($current.Trim()) { $current.TrimEnd() + "`r`n`r`n" + $block + "`r`n" } else { $block + "`r`n" }
    }

    if ($PSCmdlet.ShouldProcess($ProfilePath, "install claude-egress / codex-egress wrappers")) {
        # UTF-8 with BOM: without it, PowerShell 5.1 misreads non-ASCII as ANSI.
        $enc = New-Object System.Text.UTF8Encoding($true)
        [System.IO.File]::WriteAllText($ProfilePath, $new, $enc)
        Write-Host "Wrappers installed in $ProfilePath. Open a new shell, then run: claude-egress" -ForegroundColor Green
        Write-Host "Codex also needs base_url set once in ~/.codex/config.toml (see docs/SETUP.md)." -ForegroundColor DarkGray
    }
}
