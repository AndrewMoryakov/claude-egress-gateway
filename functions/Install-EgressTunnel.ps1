<#
.SYNOPSIS
    Installs a self-healing scheduled task that keeps the SSH tunnel to the
    gateway up.
.DESCRIPTION
    Creates (or replaces) a scheduled task that runs
        ssh -N -L <LocalPort>:127.0.0.1:<RemotePort> <SshTarget>
    with the reliability settings this project learned the hard way:

      * BatchMode=yes and ConnectTimeout - so a failed connect fails fast instead
        of blocking forever on a hidden password prompt (that once spawned
        hundreds of zombie ssh processes);
      * runs AtStartup AND repeats on an interval, so a dropped tunnel self-heals
        without a logged-in session;
      * -LogonType S4U (or -Password) so it runs whether or not you are logged in.

    Idempotent: re-running replaces the task definition.
.PARAMETER Force
    Replace an existing task without prompting.
.EXAMPLE
    Install-EgressTunnel
#>
function Install-EgressTunnel {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([object]$Config, [switch]$Force)

    if (-not $Config) { $Config = Get-EgressConfig }
    $gw = $Config.Gateway
    $ssh = Join-Path $env:WINDIR 'System32\OpenSSH\ssh.exe'
    if (-not (Test-Path $ssh)) { throw "OpenSSH client not found at $ssh. Install the Windows OpenSSH Client feature." }

    $sshArgs = @('-N',
        '-o', 'BatchMode=yes',
        '-o', 'ConnectTimeout=15',
        '-o', 'ServerAliveInterval=30',
        '-o', 'ExitOnForwardFailure=yes',
        '-L', "$($gw.LocalPort):127.0.0.1:$($gw.RemotePort)")
    if ($gw.SshKey) { $sshArgs += @('-i', $gw.SshKey) }
    $sshArgs += $gw.SshTarget

    # Start-Process detaches ssh so the task action returns immediately and the
    # ssh process survives the task engine reaping the action - a watchdog pattern.
    $psCmd = "Start-Process -FilePath '$ssh' -ArgumentList @('" + ($sshArgs -join "','") + "') -WindowStyle Hidden"
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NonInteractive -WindowStyle Hidden -Command `"$psCmd`""

    # AtStartup + repeat every 5 minutes = self-heal. The repetition re-runs the
    # action; ssh with an already-bound local port simply exits, so it is safe.
    $tAtStartup = New-ScheduledTaskTrigger -AtStartup
    $tRepeat    = New-ScheduledTaskTrigger -Once -At (Get-Date) `
        -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration ([TimeSpan]::MaxValue)

    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -MultipleInstances IgnoreNew -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)

    $principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType S4U -RunLevel Limited

    if ($PSCmdlet.ShouldProcess($gw.TaskName, "install self-healing tunnel task")) {
        $existing = Get-ScheduledTask -TaskName $gw.TaskName -ErrorAction SilentlyContinue
        if ($existing -and -not $Force -and -not $PSCmdlet.ShouldContinue("Task '$($gw.TaskName)' exists. Replace it?", "Confirm")) {
            Write-Host "Left existing task in place." -ForegroundColor Yellow
            return
        }
        if ($existing) { Unregister-ScheduledTask -TaskName $gw.TaskName -Confirm:$false }

        Register-ScheduledTask -TaskName $gw.TaskName -Action $action `
            -Trigger @($tAtStartup, $tRepeat) -Settings $settings -Principal $principal | Out-Null
        Start-ScheduledTask -TaskName $gw.TaskName
        Write-Host "Installed and started task '$($gw.TaskName)' - tunnel :$($gw.LocalPort) -> $($gw.SshTarget):$($gw.RemotePort)" -ForegroundColor Green
    }
}
