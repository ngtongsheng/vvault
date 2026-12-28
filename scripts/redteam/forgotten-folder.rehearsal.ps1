# Temporary, for the rehearsal: what the installed vvault does when Windows no longer lists the folder of a vault that is
# on, and after its service was killed. Prints facts; it does not judge. Run as an administrator on a hosted machine.
param([Parameter(Mandatory)][string]$Msi, [Parameter(Mandatory)][string]$Work)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot 'volume-lookup.ps1')

$installed = Start-Process msiexec.exe -Wait -PassThru -ArgumentList '/i', "`"$Msi`"", '/qn'
"PROBE install exit $($installed.ExitCode)"
if ($installed.ExitCode -ne 0) { exit 1 }
$exe = Join-Path $env:ProgramFiles 'vvault\vvault.exe'
$env:APPDATA = "$Work\appdata"; $env:USERPROFILE = "$Work\home"
[void](New-Item -ItemType Directory -Force $env:APPDATA, $env:USERPROFILE)

function Invoke-Vvault([string]$Arguments) {
    $ErrorActionPreference = 'Continue'
    return ("dummy-pass" | & $exe ($Arguments -split ' ') --json 2>&1 | Out-String).Trim() -replace '\s+', ' '
}

function Wait-Pipe {
    $deadline = (Get-Date).AddSeconds(60)
    while ([IO.Directory]::GetFiles('\\.\pipe\') -notcontains '\\.\pipe\vvault') { if ((Get-Date) -gt $deadline) { throw 'the service has no pipe' }; Start-Sleep -Milliseconds 300 }
}

foreach ($kind in 'shared', 'ntfs') {
    foreach ($happens in 'restart of the disk', 'forgotten in the list', 'killed service') {
        $name = "$kind$($happens.Substring(0, 3))"
        $label = "PROBE $kind, $happens |"
        $mount = "$env:USERPROFILE\vvault\$name"
        try {
            $option = $(if ($kind -eq 'shared') { ' --shared' } else { '' })
            "$label create: $(Invoke-Vvault "create $name --size 32M --quick$option --password-stdin")"
            "$label on: $(Invoke-Vvault "on $name --password-stdin")"
            $guid = Get-VolumeGuid $mount
            $disk = [VaultNative]::DiskAndPartition($guid)[0]
            [IO.File]::WriteAllText("$mount\file.txt", 'kept')
            "$label before: $(Get-VolumeState $guid $mount $disk)"
            switch ($happens) {
                'restart of the disk' {
                    Set-Disk -Number $disk -IsOffline $true
                    Set-Disk -Number $disk -IsOffline $false
                    foreach ($i in 1..3) { Start-Sleep -Seconds 2; "$label after $($i * 2) s: $(Get-VolumeState $guid $mount $disk)" }
                }
                'forgotten in the list' { Hide-AccessPath $mount $guid $disk; "$label after: $(Get-VolumeState $guid $mount $disk)" }
                'killed service' {
                    $old = (Get-CimInstance Win32_Service -Filter "Name='vvault'").ProcessId
                    Stop-Process -Id $old -Force
                    $deadline = (Get-Date).AddMinutes(3)
                    while ((Get-CimInstance Win32_Service -Filter "Name='vvault'").ProcessId -in $old, 0) { if ((Get-Date) -gt $deadline) { throw 'the service did not start again' }; Start-Sleep -Milliseconds 500 }
                    Wait-Pipe
                    Start-Sleep -Seconds 3
                    "$label after: $(Get-VolumeState $guid $mount $disk)"
                }
            }
            "$label off: $(Invoke-Vvault "off $name")"
            "$label the folder is now a: $(Get-FolderKind $mount)"
            "$label on again: $(Invoke-Vvault "on $name --password-stdin")"
            "$label the file: $(try { [IO.File]::ReadAllText("$mount\file.txt") } catch { $_.Exception.GetBaseException().Message })"
        } catch { "$label PROBE-ERROR $($_.Exception.Message)" }
        finally {
            "$label last off: $(Invoke-Vvault "off $name")"
            try { [IO.Directory]::Delete($mount) } catch { "$label folder not deleted: $($_.Exception.GetBaseException().Message)" }
        }
    }
}
Get-Content (Join-Path $env:ProgramFiles 'vvault\service\service.log') -Tail 60 | ForEach-Object { "PROBE service.log: $_" }
exit 0
