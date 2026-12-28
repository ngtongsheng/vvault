# Dot-sourced by run-elevated.ps1. Normal use with the installed build, as a member: the smoke test (two vaults on at
# once) and vaults made by the baseline build that the fixed build must still open. Uses $Exe and Format-Output.

function Select-FreeDriveLetter([string[]]$Used) {
    foreach ($code in [int][char]'Z'..[int][char]'D') {
        $letter = [string][char]$code
        # V: is never touched.
        if ($letter -ne 'V' -and $Used -notcontains $letter) { return $letter }
    }
    throw 'no free drive letter'
}

function Get-UsedDriveLetters {
    $used = @([IO.DriveInfo]::GetDrives() | ForEach-Object { $_.Name.Substring(0, 1) })
    if (Test-Path 'HKCU:\Network') { $used += @(Get-ChildItem 'HKCU:\Network' | ForEach-Object { $_.PSChildName.ToUpper() }) }
    return $used
}

function Get-VaultEnvironment([string]$Dir) {
    return "`$env:APPDATA = '$Dir\appdata'; `$env:USERPROFILE = '$Dir\home'; New-Item -ItemType Directory -Force -Path `$env:APPDATA, `$env:USERPROFILE | Out-Null"
}

# Runs the steps as the member until one does not print what it must. $null, or "<step>: <output>".
function Invoke-VaultSteps([pscredential]$Member, [scriptblock]$RunAs, [string]$Environment, [object[]]$Steps) {
    foreach ($step in $Steps) {
        $out = & $RunAs $Member ($Environment + "`n" + $step.Script)
        if ($out -notmatch [regex]::Escape($step.Expect)) { return "$($step.Name): $(Format-Output $out)" }
    }
    return $null
}

# The command lines of one test vault. $Vault: Name, Target (create's --mount or --drive part), Root (where it shows), and
# Size if it is not 8M.
function Get-VaultSteps([hashtable]$Vault, [string]$Dir) {
    $name = $Vault.Name
    $size = $(if ($Vault.Size) { $Vault.Size } else { '8M' })
    $pw = "'dummy-pass' | & '$Exe'"
    # Not Join-Path: it refuses a drive letter that is not there yet.
    $file = [IO.Path]::Combine($Vault.Root, "$name.txt")
    return @{
        Create = @{ Name = "$name create"; Script = "$pw create $name --size $size --quick --path '$Dir\$name.rsv' $($Vault.Target) --password-stdin --json"; Expect = '"ok":true' }
        On = @{ Name = "$name on"; Script = "$pw on $name --password-stdin --json"; Expect = '"ok":true' }
        Write = @{ Name = "$name write"; Script = "[IO.File]::WriteAllText('$file', '$name-one'); 'WROTE'"; Expect = 'WROTE' }
        Read = @{ Name = "$name read"; Script = "[IO.File]::ReadAllText('$file')"; Expect = "$name-one" }
        StatusOn = @{ Name = "$name status on"; Script = "& '$Exe' status --json"; Expect = "`"name`":`"$name`",`"state`":`"on`"" }
        Off = @{ Name = "$name off"; Script = "& '$Exe' off $name --json"; Expect = '"ok":true' }
        StatusOff = @{ Name = "$name status off"; Script = "& '$Exe' status --json"; Expect = "`"name`":`"$name`",`"state`":`"off`"" }
        Delete = @{ Name = "$name delete"; Script = "$pw delete $name --yes --password-stdin --json"; Expect = '"ok":true' }
    }
}

function Invoke-SmokeTest([pscredential]$Member, [string]$WorkRoot, [scriptblock]$RunAs) {
    $dir = Join-Path $WorkRoot 'smoke'
    $environment = Get-VaultEnvironment $dir
    $vaults = @('smoke', 'smoketwo') | ForEach-Object {
        $mount = Join-Path $dir "mnt-$_"
        New-Item -ItemType Directory -Force -Path $mount | Out-Null
        Get-VaultSteps @{ Name = $_; Target = "--mount '$mount'"; Root = $mount } $dir
    }
    $one, $two = $vaults
    # Both are on from the second "on" to the first "off".
    $steps = @(
        $one.Create, $two.Create, $one.On, $two.On, $one.Write, $two.Write, $one.Read, $two.Read, $one.StatusOn, $two.StatusOn,
        $one.Off, $two.Read, $two.Off, $one.StatusOff, $two.StatusOff, $one.On, $one.Read, $one.Off, $one.Delete, $two.Delete
    )
    $failed = Invoke-VaultSteps $Member $RunAs $environment $steps
    if (-not $failed) { return 'PASS two vaults on at once: create, on, write+read, status, off, on again, re-read, off, delete' }
    # Leave nothing mounted: best-effort off and delete before reporting.
    foreach ($tail in $one.Off, $two.Off, $one.Delete, $two.Delete) {
        try { [void](& $RunAs $Member ($environment + "`n" + $tail.Script)) } catch { Write-Log "smoke cleanup step failed: $($_.Exception.Message)" }
    }
    return "FAIL $failed"
}

# 'Create' with the baseline build makes each vault, writes a file and turns it off; 'Open' with the fixed build reads it
# back. One vault shows as a folder, one as a drive letter.
function Invoke-OldVaultTest([ValidateSet('Create', 'Open')][string]$Phase, [pscredential]$Member, [string]$WorkRoot, [scriptblock]$RunAs, [string]$Letter) {
    $dir = Join-Path $WorkRoot 'oldvault'
    $mount = Join-Path $dir 'mnt'
    New-Item -ItemType Directory -Force -Path $mount | Out-Null
    $environment = Get-VaultEnvironment $dir
    $failures = @()
    foreach ($vault in @{ Name = 'oldfolder'; Target = "--mount '$mount'"; Root = $mount }, @{ Name = 'oldletter'; Target = "--drive $Letter"; Root = "$($Letter):\" }) {
        $v = Get-VaultSteps $vault $dir
        if ($Phase -eq 'Create') { $steps = @($v.Create, $v.On, $v.Write, $v.Read, $v.Off, $v.StatusOff) }
        else { $steps = @($v.On, $v.Read, $v.Off, $v.StatusOff, $v.Delete) }
        $failed = Invoke-VaultSteps $Member $RunAs $environment $steps
        if ($failed) {
            $failures += $failed
            try { [void](& $RunAs $Member ($environment + "`n" + $v.Off.Script)) } catch { Write-Log "old vault cleanup step failed: $($_.Exception.Message)" }
        }
    }
    if ($failures) { return "FAIL $($failures -join ' | ')" }
    if ($Phase -eq 'Create') { return "PASS made as a folder and as drive $($Letter):, written, off" }
    return "PASS the baseline's vaults opened as a folder and as drive $($Letter):, read back, off"
}

# Ends the service as a crash does and waits until it runs again, started by Windows or, if it does not, by this.
function Restart-CrashedService([bool]$StartsItself) {
    $old = (Get-CimInstance Win32_Service -Filter "Name='vvault'").ProcessId
    Stop-Process -Id $old -Force
    if (-not $StartsItself) {
        # A start is ignored while Windows still takes the service for running.
        [void](Wait-Until -Seconds 30 -Condition { (Get-Service vvault).Status -eq 'Stopped' })
        Start-Service vvault
    }
    $back = Wait-Until -Seconds 120 -Condition {
        (Get-CimInstance Win32_Service -Filter "Name='vvault'").ProcessId -notin $old, 0 -and
        [IO.Directory]::GetFiles('\\.\pipe\') -contains '\\.\pipe\vvault'
    }
    if (-not $back) { throw 'the service did not start again in 120 s' }
}

function Get-CrashFileScript([string]$Mount, [string]$Name, [string]$File) {
    $path = "$Mount\$File.txt"
    if ($File -ne 'flushed') { return "[IO.File]::WriteAllText('$path', '$Name-$File')`n" }
    return @"
`$bytes = [Text.Encoding]::ASCII.GetBytes('$Name-$File')
`$stream = [IO.File]::Create('$path')
try { `$stream.Write(`$bytes, 0, `$bytes.Length); `$stream.Flush(`$true) } finally { `$stream.Dispose() }

"@
}

# "<file> KEPT", "LOST" or "CHANGED" for each, in one line.
function Get-CrashLookScript([string]$Mount, [string]$Name, [string[]]$Files) {
    return "`$seen = foreach (`$file in '$($Files -join "','")') {
    `$path = '$Mount\' + `$file + '.txt'
    if (-not [IO.File]::Exists(`$path)) { `$file + ' LOST' }
    elseif ([IO.File]::ReadAllText(`$path) -ceq ('$Name-' + `$file)) { `$file + ' KEPT' } else { `$file + ' CHANGED' }
}
'FILES ' + (`$seen -join ', ')"
}

# The service ends while a vault is on. The vault has to turn on again with its files, at once and after an "off", which
# must not leave the folder as a link. $StartsItself: Windows has to start the service again, which 0.4.1 did not ask
# for; there the test starts it, or everything after this would fail. Every kind and both ways run, whatever the ones
# before did.
# What has to be there afterwards, with its content:
#   earlier  from an "on" before this one; only where "off" comes first, so the other vaults crash in their first "on"
#   settled  saved like most programs do, without a flush, 30 s before the kill; not on 0.4.1, to save the time
#   flushed  as a program does that must not lose it
# Where "on" comes first, nothing is flushed after "settled", which could take it along. Where "off" comes first,
# "flushed" is written right before the kill.
#   late     saved without a flush right before the kill; only noted, it may still be in Windows' memory
function Invoke-CrashTest([pscredential]$Member, [string]$WorkRoot, [scriptblock]$RunAs, [string[]]$Kinds, [bool]$StartsItself) {
    . (Join-Path $PSScriptRoot 'volume-lookup.ps1')
    $dir = Join-Path $WorkRoot 'crash'
    $environment = Get-VaultEnvironment $dir
    $failures = @()
    foreach ($kind in $Kinds) {
        foreach ($way in 'on', 'off') {
            $name = "crash$kind$way"
            $mount = "$dir\home\vvault\$name"
            $target = "--mount '$mount'$(if ($kind -eq 'shared') { ' --shared' })"
            $v = Get-VaultSteps @{ Name = $name; Target = $target; Root = $mount; Size = '32M' } $dir
            $write = {
                param([string[]]$Files)
                $script = -join ($Files | ForEach-Object { Get-CrashFileScript $mount $name $_ })
                return @{ Name = "$name write $($Files -join ' and ')"; Script = "$script'WROTE'"; Expect = 'WROTE' }
            }
            $files = @('settled', 'flushed', 'late')
            $before = @($v.Create, $v.On)
            if ($way -eq 'off') {
                $files = @('earlier') + $files
                $before += (& $write 'earlier'), $v.Off, $v.On
            }
            if (-not $StartsItself) {
                $files = @($files | Where-Object { $_ -ne 'settled' })
                $last = & $write 'flushed', 'late'
            } elseif ($way -eq 'on') {
                $before += & $write 'flushed', 'settled'
                $last = & $write 'late'
            } else {
                $before += & $write 'settled'
                $last = & $write 'flushed', 'late'
            }
            $failed = $null
            try {
                $failed = Invoke-VaultSteps $Member $RunAs $environment $before
                if (-not $failed) {
                    # Nothing touches the vault in this time.
                    if ($StartsItself) { Start-Sleep -Seconds 30 }
                    $failed = Invoke-VaultSteps $Member $RunAs $environment @($last)
                }
                if (-not $failed) {
                    $guid = Get-VolumeGuid $mount
                    $clock = [Diagnostics.Stopwatch]::StartNew()
                    Restart-CrashedService $StartsItself
                    Write-Log "crash | $kind, first $way | the service runs again after $([int]$clock.Elapsed.TotalSeconds) s; the folder is a: $(Get-FolderKind $mount)"
                    if ($way -eq 'off') {
                        $failed = Invoke-VaultSteps $Member $RunAs $environment @($v.Off)
                        $left = Get-FolderKind $mount
                        Write-Log "crash | $kind, first $way | off after $([int]$clock.Elapsed.TotalSeconds) s, volume $guid; the folder is a: $left"
                        if (-not $failed -and $left -eq 'link') { $failed = 'off said ok and left the folder as a link' }
                    }
                    # Also after a failure: the next question is whether the vault is lost to its owner.
                    $on = Invoke-VaultSteps $Member $RunAs $environment @($v.On)
                    if (-not $on) {
                        $seen = Format-Output (& $RunAs $Member (Get-CrashLookScript $mount $name $files))
                        Write-Log "crash | $kind, first $way | $seen"
                        $gone = @($files | Where-Object { $_ -ne 'late' -and $seen -cnotmatch "\b$_ KEPT\b" })
                        if ($gone) { $on = "not there as written: $($gone -join ', ') ($seen)" }
                        $off = Invoke-VaultSteps $Member $RunAs $environment @($v.Off, $v.StatusOff)
                        if ($off) { $on = "$(if ($on) { "$on; " })$off" }
                    }
                    Write-Log "crash | $kind, first $way | on, read and off after $([int]$clock.Elapsed.TotalSeconds) s: $(if ($on) { $on } else { 'ok' })"
                    if ($on) { $failed = "$(if ($failed) { "$failed; " })$on" }
                }
            } catch { $failed = $_.Exception.Message }
            if ($failed) { $failures += "$kind, first $($way): $failed" }
            foreach ($tail in $v.Off, $v.Delete) { try { [void](& $RunAs $Member ($environment + "`n" + $tail.Script)) } catch {} }
            # A link that is left would keep the work folder from being removed. Never with what is behind it.
            if ((Get-FolderKind $mount) -eq 'link') { try { [IO.Directory]::Delete($mount) } catch { Write-Log "crash | a link is left: $($_.Exception.Message)" } }
        }
    }
    if ($failures) { return "FAIL $($failures -join '; ')" }
    return "PASS the service was killed while a vault was on ($($Kinds -join ' and ')): it turned on again with its files, at once and after off"
}
