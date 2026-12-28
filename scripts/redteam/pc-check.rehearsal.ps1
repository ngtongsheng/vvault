# Checks shared vaults of vvault on this PC. Start it from a NORMAL window (not as administrator):
#   powershell -NoProfile -ExecutionPolicy Bypass -File <this file>
# One admin prompt, then it waits until you press Enter. About 5 minutes of steps that the script shows, then about
# 20 minutes without you.
# Turn every vault off and close the Vault window first. Do not plug in or pull out any drive while it runs.
# The installed vvault 0.4.1 is removed for the test and put back. Test vaults only, in folders the script makes; your
# vault list and your vault files are not read or changed. The last line is PASS or FAIL <case>.
#
#   -SelfTest     no admin rights, changes nothing on the PC: shows that the guards work.
#   -CleanupOnly  only undoes what an earlier run that did not finish left.
#   -Only <part>  hand: only the steps that you do. shared: only the attacks on shared vaults. both: these two, without the
#                 first pass and the cases of older versions.
#   -Rehearse     for the hosted Windows runner: no person, no sleep; -Source and -FixedMsi use a build of that job.
param(
    [switch]$SelfTest,
    [switch]$CleanupOnly,
    [ValidateSet('', 'hand', 'shared', 'both')][string]$Only = '',
    [switch]$Rehearse,
    [string]$Source = '',
    [string]$FixedMsi = '',
    # The rest is how the script starts itself with admin rights.
    [switch]$Worker,
    [string]$WorkDir = '',
    [int]$OwnerPid = 0,
    [string]$OwnerSid = ''
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-StrictMode -Version 2

$Repository = 'ngtongsheng/vvault'
$Commit = '24ece4472edcfb408151564a5222450757b1f004'
$RunId = '52275997918'
$FixedName = 'vvault-0.5.0-x86_64.msi'
$FixedHash = '5186923630b603143a9f1359c89800aa9c78bdd9891640be0944a3abd1b7bc0f'
$BaselineVersion = '0.4.1'
$TestVersion = '0.5.0'
$BaselineName = "vvault-$BaselineVersion-x86_64.msi"
$BaselineHash = '5a30a94c40dc2e86096af0a11538bedbf4b4e97076fbc649441257a765686acb'
$VaultName = 'pccheck'

$WithHand = $Only -ne 'shared'
$CaseSet = switch ($Only) { '' { 'All' } 'hand' { 'None' } default { 'Shared' } }

if (-not $WorkDir) { $WorkDir = Join-Path $env:LOCALAPPDATA 'vvault-pc-check' }
$HandDir = Join-Path $WorkDir 'hand'
$MsiDir = Join-Path $WorkDir 'msi'
$WorkerOut = Join-Path $WorkDir 'worker.out'
$WorkerExit = Join-Path $WorkDir 'worker.exit'
$RunLog = Join-Path $env:TEMP 'vvault-redteam.log'
$CleanupLog = Join-Path $env:TEMP 'vvault-redteam-cleanup.log'
$RestoreRecord = Join-Path $env:TEMP 'vvault-redteam-restore.json'
$InstalledExe = Join-Path $env:ProgramFiles 'vvault\vvault.exe'
$InstalledGui = Join-Path $env:ProgramFiles 'vvault\vvault-gui.exe'
$PowerShellExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

# ---- small parts ---------------------------------------------------------------------------------------------------

function Say([string]$Text) { Write-Host ('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Text) }

# Says it and keeps it for the log.
$script:Notes = @()
function Note([string]$Text) {
    Say $Text
    $script:Notes += 'steps: [{0:HH:mm:ss}] {1}' -f (Get-Date), $Text
}

# Runs a program with a time limit and returns its exit code and output. $Arguments is one command line.
function Invoke-Timed([string]$File, [string]$Arguments, [int]$Seconds, [string]$Directory = $env:TEMP) {
    $out = Join-Path $env:TEMP ('pccheck-' + [Guid]::NewGuid().ToString('N'))
    try {
        $process = Start-Process -FilePath $File -ArgumentList $Arguments -WorkingDirectory $Directory -NoNewWindow -PassThru `
            -RedirectStandardOutput "$out.out" -RedirectStandardError "$out.err"
        # Without this the exit code is not there later.
        [void]$process.Handle
        if (-not $process.WaitForExit($Seconds * 1000)) {
            & (Join-Path $env:SystemRoot 'System32\taskkill.exe') /T /F /PID $process.Id | Out-Null
            throw "$([IO.Path]::GetFileName($File)) did not end in $Seconds s"
        }
        $text = @(Get-Content -LiteralPath "$out.out", "$out.err" -ErrorAction SilentlyContinue) -join "`n"
        return [pscustomobject]@{ Exit = $process.ExitCode; Output = $text }
    } finally {
        Remove-Item -LiteralPath "$out.out", "$out.err" -Force -ErrorAction SilentlyContinue
    }
}

function Assert-Run($Result, [string]$What) {
    if ($Result.Exit -ne 0) { throw "$What failed with exit $($Result.Exit): $($Result.Output)" }
}

function Assert-Hash([string]$Path, [string]$Expected) {
    $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    if ($actual -ne $Expected) { throw "wrong checksum for $([IO.Path]::GetFileName($Path)); nothing is installed from it" }
}

# Deletes a folder of this script, and nothing outside $Root. A mounted vault is a reparse point: left alone.
function Remove-OwnFolder([string]$Path, [string]$Root) {
    $full = [IO.Path]::GetFullPath($Path)
    $base = [IO.Path]::GetFullPath($Root).TrimEnd('\')
    if ($full -ne $base -and -not $full.StartsWith("$base\", [StringComparison]::OrdinalIgnoreCase)) { throw "refusing to delete $full, which is not in $base" }
    if ([IO.Path]::GetFileName($base) -notlike 'vvault-pc-check*') { throw "refusing to delete in $base, which this script did not make" }
    if (-not (Test-Path -LiteralPath $full)) { return }
    $links = @(Get-ChildItem -LiteralPath $full -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint })
    if ($links.Count -gt 0) { throw "$full holds a mounted vault or a link ($($links[0].FullName)); it is left as it is" }
    Remove-Item -LiteralPath $full -Recurse -Force
}

# ---- the state of the PC and the guards ----------------------------------------------------------------------------

function Get-InstalledVersions([string]$DisplayName) {
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    return @(Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue |
        Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -eq $DisplayName } |
        ForEach-Object { [string]$_.DisplayVersion })
}

# Read without admin rights, and without the vault list.
function Get-MachineState {
    $service = Get-Service -Name 'vvault' -ErrorAction SilentlyContinue
    return @{
        PowerShellOk = ($PSVersionTable.PSVersion.Major -eq 5 -and [Environment]::Is64BitProcess)
        Elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        OldInstalled = (@(Get-InstalledVersions 'rsvault').Count -gt 0)
        Versions = @(Get-InstalledVersions 'vvault')
        # Every vault that is on has a disk of this name, whoever turned it on.
        VaultDisks = @(Get-CimInstance -ClassName Win32_DiskDrive | Where-Object { $_.Model -like 'VVAULT*' }).Count
        WindowOpen = [bool](Get-Process -Name 'vvault-gui' -ErrorAction SilentlyContinue)
        Unfinished = [bool]((Test-Path -LiteralPath $RestoreRecord) -or @(Get-LocalUser -Name 'vvrt-*' -ErrorAction SilentlyContinue).Count)
        TestAccounts = @(Get-LocalUser -Name 'vvrt-*' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
        ServiceRuns = [bool]($service -and $service.Status -eq 'Running')
    }
}

# Why the run must not start, before any admin prompt; '' if it may.
function Get-StopReason([hashtable]$State, [bool]$AllowElevated) {
    if (-not $State.PowerShellOk) { return 'powershell: start it with 64-bit Windows PowerShell 5.1, the command at the top of this file' }
    if ($State.Elevated -and -not $AllowElevated) { return 'elevated: start it from a normal window, not as administrator' }
    if ($State.OldInstalled) { return "old-install: rsvault 0.3.x is installed. First run $([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\L19\assets\install-vvault.ps1')))" }
    if ($State.VaultDisks -gt 0) { return 'vault-on: a vault is on. Turn every vault off (after a check that was stopped: restart Windows), then run this again' }
    if ($State.WindowOpen) { return 'window-open: close the Vault window, then run this again' }
    $allowed = @($BaselineVersion)
    # An earlier run that did not finish can have left the test build.
    if ($State.Unfinished) { $allowed += $TestVersion }
    $other = @($State.Versions | Where-Object { $allowed -notcontains $_ })
    if ($other.Count -gt 0) { return "version: vvault $($other[0]) is installed; this check puts $BaselineVersion back, so it runs only with $BaselineVersion or none" }
    return ''
}

# ---- the verdict ---------------------------------------------------------------------------------------------------

# 'PASS', or 'FAIL' and what is not right. $Lines: the log of run-elevated.ps1.
function Get-Verdict([string[]]$Lines, [int]$ExitCode, [string]$VersionBefore, [string]$VersionAfter, [string[]]$Left, [string]$CaseSet = 'All', [bool]$WithHand = $true) {
    $text = @($Lines)
    $failed = @($text | Where-Object { $_ -match '\] FAILED: ' } | Select-Object -Last 1)
    if ($failed) {
        $parts = @(($failed[0] -replace '^.*?\] FAILED: ', '') -split ' \| ')
        $known = @($parts | ForEach-Object { if ($_ -match '^(RT-\d+|smoke test|crash test|old vault|hand|cleanup|restore|run aborted)') { $Matches[1] } } | Select-Object -Unique)
        if (-not $known) { $known = @($parts[0]) }
        return "FAIL $($known -join ', ') (see the log)"
    }
    if ($VersionAfter -ne $VersionBefore) { return "FAIL restore (vvault before: '$VersionBefore', now: '$VersionAfter')" }
    if (@($Left).Count -gt 0) { return "FAIL cleanup ($($Left -join ', '))" }
    if ($ExitCode -ne 0 -or -not $text -or $text[-1] -notmatch '\] done$') { return 'FAIL run (it did not end with done)' }
    if ($CaseSet -eq 'All') {
        # Errors in the first pass do not fail the runner. Only the shared vaults are new, so only they may fail there.
        $first = @($text | Where-Object { $_ -match '\] RESULT baseline RT-' })
        if ($first.Count -eq 0) { return 'FAIL baseline (no result of the first pass)' }
        foreach ($line in $first) {
            if ($line -match '\] RESULT baseline (RT-(?!16)\d+) (?!SAFE:)') { return "FAIL baseline $($Matches[1])" }
        }
    }
    if ($CaseSet -ne 'None') {
        $again = $(if ($CaseSet -eq 'All') { 2 } else { 1 })
        if (@($text | Where-Object { $_ -match '\] RESULT fixed RT-16 SAFE:' }).Count -ne 5) { return 'FAIL RT-16 (not all 5 shared cases ran)' }
        if (@($text | Where-Object { $_ -match '\] RESULT fixed RT-08 SAFE:' }).Count -ne $again) { return 'FAIL RT-08 (not run again after the shared vaults)' }
    }
    if ($CaseSet -ne 'None' -and -not ($text -match '\] RESULT fixed crash PASS')) { return 'FAIL crash test (it did not run)' }
    if ($WithHand) {
        if (-not ($text -match 'hand: volume filesystem=exFAT bus=iSCSI closed=True')) { return 'FAIL hand (no shared vault seen on iSCSI)' }
        if (-not ($text -match '\] RESULT hand PASS')) { return 'FAIL hand (the steps did not pass)' }
    }
    return 'PASS'
}

# ---- what may leave this PC ------------------------------------------------------------------------------------------

function Get-PrivateNames {
    $names = @($env:COMPUTERNAME, $env:USERNAME, $env:USERDOMAIN)
    $account = Get-LocalUser -Name $env:USERNAME -ErrorAction SilentlyContinue
    if ($account -and $account.FullName) { $names += $account.FullName }
    return @($names | Where-Object { $_ } | Sort-Object -Unique | Sort-Object Length -Descending)
}

$Email = '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'

function ConvertTo-Scrubbed([string]$Text, [string[]]$Names, [string]$ProfileDir) {
    if ($ProfileDir) { $Text = [regex]::Replace($Text, [regex]::Escape($ProfileDir), '%USERPROFILE%', 'IgnoreCase') }
    $Text = $Text -replace '([A-Z]:\\+Users\\+)(?!Public\b|vvrt-|<)[^\\"''\r\n]+?(?=\\|["''\r\n]|$| )', '$1<name>'
    $Text = $Text -replace 'S-1-5-21(-\d+)+', 'S-1-5-21-x'
    $Text = $Text -replace $Email, '<email>'
    foreach ($name in $Names) {
        $Text = [regex]::Replace($Text, "(?<![A-Za-z0-9_])$([regex]::Escape($name))(?![A-Za-z0-9_])", '<name>', 'IgnoreCase')
    }
    return $Text
}

# What of the names is still in the text.
function Find-Private([string]$Text, [string[]]$Names) {
    $found = @()
    foreach ($name in $Names) {
        if ($Text -match "(?<![A-Za-z0-9_])$([regex]::Escape($name))(?![A-Za-z0-9_])") { $found += $name }
    }
    if ($Text -match 'S-1-5-21-\d' -or $Text -match $Email) { $found += 'an account number or address' }
    return $found
}

# ---- the steps at the PC ---------------------------------------------------------------------------------------------

function Set-VaultEnvironment {
    $env:APPDATA = Join-Path $HandDir 'appdata'
    $env:USERPROFILE = Join-Path $HandDir 'home'
}

# The test vault's entry as the installed vvault sees it, with the list of the hand folder; $null if there is none.
function Get-HandVault {
    $saved = $env:APPDATA, $env:USERPROFILE
    try {
        Set-VaultEnvironment
        $result = Invoke-Timed $InstalledExe 'status --json' 30
        Assert-Run $result 'vvault status'
        return ($result.Output | ConvertFrom-Json).vaults | Where-Object { $_.name -eq $VaultName } | Select-Object -First 1
    } finally { $env:APPDATA, $env:USERPROFILE = $saved }
}

# The Vault window with the list of the hand folder, never with the real one.
function Start-HandWindow {
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $InstalledGui
    $info.UseShellExecute = $false
    $info.EnvironmentVariables['APPDATA'] = Join-Path $HandDir 'appdata'
    $info.EnvironmentVariables['USERPROFILE'] = Join-Path $HandDir 'home'
    return [Diagnostics.Process]::Start($info)
}

function Invoke-HandCommand([string]$Arguments) {
    $saved = $env:APPDATA, $env:USERPROFILE
    try {
        Set-VaultEnvironment
        $result = Invoke-Timed $env:ComSpec "/c echo dummy-pass| `"$InstalledExe`" $Arguments --json" 90
        Assert-Run $result "vvault $Arguments"
    } finally { $env:APPDATA, $env:USERPROFILE = $saved }
}

# What there is of the person's step: tells "nobody did it" from "the window does not work".
function Get-StepState {
    try {
        $vault = Get-HandVault
        if ($vault) { $text = "vault in the list: yes, kind $($vault.kind), state $($vault.state), file missing: $($vault.file_missing)" }
        else { $text = 'vault in the list: no' }
    } catch { $text = "vault list: $($_.Exception.Message)" }
    $window = $script:Window
    if (-not $window) { return "$text; no window was started" }
    try {
        $window.Refresh()
        if ($window.HasExited) { return "$text; window: ended with exit code $($window.ExitCode)" }
        $seconds = [int]((Get-Date) - $window.StartTime).TotalSeconds
        return "$text; window: runs for $seconds s, on screen: $($window.MainWindowHandle -ne [IntPtr]::Zero), answers: $($window.Responding), processor time $([int]$window.TotalProcessorTime.TotalSeconds) s"
    } catch { return "$text; window: $($_.Exception.Message)" }
}

function Test-EnterPressed {
    while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq [ConsoleKey]::Enter) { return $true } }
    return $false
}

# Nobody has to be at the PC when the installation is ready: the clock of step 1 starts with Enter. $false if nobody came.
function Wait-ForPerson([int]$Seconds, [scriptblock]$Pressed, [scriptblock]$StillWorth = { $true }) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $said = 0
    while ($clock.Elapsed.TotalSeconds -lt $Seconds) {
        if (& $Pressed) { return $true }
        if (-not (& $StillWorth)) { throw 'the part with admin rights ended' }
        if ($clock.Elapsed.TotalSeconds - $said -ge 60) {
            $said = [int]$clock.Elapsed.TotalSeconds
            Write-Host "  press Enter in this window to start ($([int](($Seconds - $said) / 60)) min left)" -ForegroundColor Yellow
        }
        Start-Sleep -Milliseconds 200
    }
    return $false
}

# Waits for the condition, and says now and then how long is left.
function Wait-Step([string]$What, [int]$Seconds, [scriptblock]$Condition, [scriptblock]$StillWorth = { $true }) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $said = 0
    while ($true) {
        if (& $Condition) { return }
        if (-not (& $StillWorth)) { throw 'the part with admin rights ended' }
        if ($clock.Elapsed.TotalSeconds -ge $Seconds) { throw "$What did not happen in $([int]($Seconds / 60)) minutes" }
        if ($clock.Elapsed.TotalSeconds - $said -ge 60) {
            $said = [int]$clock.Elapsed.TotalSeconds
            Note "still waiting: $What ($([int](($Seconds - $said) / 60)) min left); $(Get-StepState)"
        }
        Start-Sleep -Seconds 2
    }
}

# $true once Windows says it went to sleep and, at least a minute later, woke.
function Test-Slept([datetime]$Since) {
    $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = $Since; Id = 1, 42, 107, 506, 507 } -ErrorAction SilentlyContinue |
        Where-Object { $_.ProviderName -eq 'Microsoft-Windows-Kernel-Power' -or $_.ProviderName -eq 'Microsoft-Windows-Power-Troubleshooter' })
    $down = @($events | Where-Object { $_.Id -eq 42 -or $_.Id -eq 506 } | Sort-Object TimeCreated | Select-Object -First 1)
    if (-not $down) { return $false }
    return [bool]($events | Where-Object { ($_.Id -eq 1 -or $_.Id -eq 107 -or $_.Id -eq 507) -and ($_.TimeCreated - $down[0].TimeCreated).TotalSeconds -ge 60 })
}

function Request-VolumeCheck([int]$Number, [string]$Mount, [scriptblock]$StillWorth) {
    [IO.File]::WriteAllText((Join-Path $HandDir "check-$Number.part"), $Mount)
    [IO.File]::Move((Join-Path $HandDir "check-$Number.part"), (Join-Path $HandDir "check-$Number"))
    $answer = Join-Path $HandDir "answer-$Number"
    Wait-Step 'the check of the volume' 120 { Test-Path -LiteralPath $answer } $StillWorth
    $text = [IO.File]::ReadAllText($answer)
    if ($text -ne 'OK') { throw $text }
}

function Invoke-Steps([scriptblock]$StillWorth) {
    $step = 'start'
    $script:Window = $null
    try {
        if (-not $Rehearse) {
            Write-Host ''
            Write-Host 'READY. Three steps for you, about 5 minutes. Press Enter in this window to start.' -ForegroundColor Yellow
            # Keys from before do not count.
            [void](Test-EnterPressed)
            if (-not (Wait-ForPerson (20 * 60) { Test-EnterPressed } $StillWorth)) {
                Note 'nobody pressed Enter in 20 minutes, so the steps were left out; the rest goes on'
                [IO.File]::WriteAllText((Join-Path $HandDir 'finished'), 'SKIPPED nobody pressed Enter in 20 minutes')
                return
            }
            Note 'Enter pressed: somebody is at the PC'
        }
        $step = 'new-vault'
        $script:Window = Start-HandWindow
        if ($Rehearse) {
            Start-Sleep -Seconds 5
            Note "rehearsal: $(Get-StepState)"
            if (-not $script:Window.HasExited) { $script:Window.Kill(); [void]$script:Window.WaitForExit(10000) }
            Invoke-HandCommand "create $VaultName --size 32M --shared --quick --password-stdin"
            Invoke-HandCommand "on $VaultName --password-stdin"
        } else {
            Write-Host ''
            Write-Host 'STEP 1 of 3. In the Vault window that just opened (it starts empty; not in sight: click it in the taskbar):' -ForegroundColor Yellow
            Write-Host "  + New vault. Name $VaultName, size 32 MB, Next. Choose 'Windows and Mac', Next."
            Write-Host '  Password dummy-pass twice, Create. Then click the box, type dummy-pass, Turn on.'
            Write-Host '  Nothing to type here: the script sees it.'
            Start-Sleep -Seconds 5
            Note "step 1 started; $(Get-StepState)"
        }
        $script:Opened = 1
        Wait-Step 'the vault pccheck turned on' 600 {
            $v = Get-HandVault
            if ($v -and $v.state -eq 'on') { return $true }
            if (-not $Rehearse -and $script:Window.HasExited) {
                Note "the Vault window ended; $(Get-StepState)"
                if ($script:Opened -ge 3) { throw 'the Vault window ended three times' }
                $script:Opened++
                $script:Window = Start-HandWindow
            }
            return $false
        } $StillWorth
        $vault = Get-HandVault
        if ($vault.kind -ne 'shared') { throw "the vault is $($vault.kind), not 'Windows and Mac'" }
        $mount = ([string]$vault.mount).TrimEnd('\')
        if (-not $mount.StartsWith("$HandDir\", [StringComparison]::OrdinalIgnoreCase)) { throw 'the vault is not in the test folder' }
        $probe = Join-Path $mount 'probe.txt'
        [IO.File]::WriteAllText($probe, 'before sleep')
        Request-VolumeCheck 1 $mount $StillWorth
        Note 'RESULT step 1: a shared vault made and turned on'

        $step = 'sleep'
        if ($Rehearse) {
            Say 'rehearsal: no sleep'
        } else {
            $since = Get-Date
            Write-Host ''
            Write-Host 'STEP 2 of 3. Put the PC to sleep now: Start, Power, Sleep.' -ForegroundColor Yellow
            Write-Host '  Wait 2 minutes, wake it, sign in. Leave the vault on. Nothing to type here.'
            Wait-Step 'sleep of a minute or more, and waking' 900 { Test-Slept $since } $StillWorth
            Note 'RESULT step 2: Windows slept and woke'
        }
        Start-Sleep -Seconds 5
        Wait-Step 'the file reads again after waking' 90 { try { [IO.File]::ReadAllText($probe) -eq 'before sleep' } catch { $false } } $StillWorth
        [IO.File]::WriteAllText($probe, 'after sleep')
        if ([IO.File]::ReadAllText($probe) -ne 'after sleep') { throw 'a write after waking did not read back' }
        if ((Get-HandVault).state -ne 'on') { throw 'status does not say on' }
        Request-VolumeCheck 2 $mount $StillWorth

        $step = 'off'
        if ($Rehearse) {
            Invoke-HandCommand "off $VaultName"
        } else {
            Write-Host ''
            Write-Host 'STEP 3 of 3. In the Vault window: click the red box to turn it off, then close the window.' -ForegroundColor Yellow
        }
        Wait-Step 'vault off and window closed' 600 {
            (Get-HandVault).state -eq 'off' -and -not (Get-Process -Name 'vvault-gui' -ErrorAction SilentlyContinue)
        } $StillWorth
        Note 'RESULT step 3: off'
        $result = 'PASS'
        if (-not $Rehearse) { Write-Host ''; Write-Host 'Done with your part. Leave this window open, about 20 minutes. Do not plug in drives.' -ForegroundColor Green }
    } catch {
        $result = "FAIL $step $($_.Exception.Message)"
        Note "step failed: $result; $(Get-StepState)"
        if ($script:Window -and -not $script:Window.HasExited) { $script:Window.Kill() }
    }
    [IO.File]::WriteAllText((Join-Path $HandDir 'finished'), $result)
}

# ---- with admin rights -----------------------------------------------------------------------------------------------

function Invoke-Worker {
    $code = 1
    try {
        if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $OwnerSid) {
            throw 'the admin prompt was answered with another account; sign in with an administrator account and run this again'
        }
        # The PC must not fall asleep by itself while nobody is at it. Sleep started by hand still works.
        $keep = Add-Type -Namespace PcCheck -Name Power -PassThru -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
        [void]$keep::SetThreadExecutionState([uint32]2147483649)
        Assert-Hash (Join-Path $MsiDir $BaselineName) $BaselineHash
        if (-not $FixedMsi) {
            $script:FixedMsi = Join-Path $MsiDir $FixedName
            Assert-Hash $script:FixedMsi $FixedHash
        }
        $redteam = Join-Path $Source 'scripts\redteam'
        if ((Test-Path -LiteralPath $RestoreRecord) -or @(Get-LocalUser -Name 'vvrt-*' -ErrorAction SilentlyContinue).Count) {
            $cleanup = Invoke-Timed $PowerShellExe "-NoProfile -ExecutionPolicy Bypass -File `"$redteam\run-elevated.ps1`" -Cleanup -BaselineMsi `"$MsiDir\$BaselineName`" -FixedMsi `"$FixedMsi`"" 900
            [IO.File]::AppendAllText($WorkerOut + '.cleanup', $cleanup.Output)
            Assert-Run $cleanup 'undoing the earlier run'
        }
        if (-not $CleanupOnly) {
            $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$redteam\watch-run.ps1`" -Msi `"$FixedMsi`" -BaselineMsi `"$MsiDir\$BaselineName`" " +
                "-Evidence `"$WorkDir\evidence`" -CaseSet $CaseSet -TotalMinutes 100"
            if ($WithHand) { $arguments += " -HandFolder `"$HandDir`" -HandOwnerPid $OwnerPid" }
            $run = Start-Process -FilePath $PowerShellExe -ArgumentList $arguments -WindowStyle Hidden -PassThru `
                -RedirectStandardOutput $WorkerOut -RedirectStandardError "$WorkerOut.err"
            [void]$run.Handle
            if (-not $run.WaitForExit(110 * 60000)) {
                & (Join-Path $env:SystemRoot 'System32\taskkill.exe') /T /F /PID $run.Id | Out-Null
                throw 'the run did not end in 110 minutes'
            }
            $code = $run.ExitCode
            # A run that was ended for hanging had no chance to clean up.
            if ($code -ne 0 -and (Test-Path -LiteralPath $RestoreRecord)) {
                $cleanup = Invoke-Timed $PowerShellExe "-NoProfile -ExecutionPolicy Bypass -File `"$redteam\run-elevated.ps1`" -Cleanup -BaselineMsi `"$MsiDir\$BaselineName`" -FixedMsi `"$FixedMsi`"" 900
                [IO.File]::AppendAllText($WorkerOut + '.cleanup', $cleanup.Output)
            }
        } else { $code = 0 }
    } catch {
        [IO.File]::AppendAllText($WorkerOut + '.err', "$($_.Exception.Message)`r`n")
    } finally {
        [IO.File]::WriteAllText($WorkerExit, "$code")
    }
    exit $code
}

# ---- without admin rights --------------------------------------------------------------------------------------------

function Get-VaultVersion { return (@(Get-InstalledVersions 'vvault') -join ',') }

# A result of the released version as the screen shows it: what is known of it, not a failure.
function Format-BaselineLine([string]$Line) {
    $Line = $Line -replace '(RESULT baseline RT-16) ERROR.*', "`$1 cannot run on $BaselineVersion, as expected"
    $Line = $Line -replace '(RESULT baseline crash) FAIL.*(left the folder as a link|os error 183).*', "`$1 $BaselineVersion has this defect, only noted"
    return $Line -replace '(RESULT baseline crash) FAIL (.*)', "`$1 did not pass on $BaselineVersion for another reason, only noted: `$2"
}

# Shows the lines that the run added to its output since the last call.
$script:Shown = 0L
function Show-Progress {
    if (-not (Test-Path -LiteralPath $WorkerOut)) { return }
    $file = [IO.File]::Open($WorkerOut, 'Open', 'Read', 'ReadWrite')
    try {
        [void]$file.Seek($script:Shown, 'Begin')
        $reader = New-Object IO.StreamReader($file)
        $new = $reader.ReadToEnd()
        $script:Shown = $file.Position
    } finally { $file.Close() }
    # The service's lines go into the log, not onto the screen. The first pass is the released version, which has no
    # shared vaults.
    foreach ($line in $new -split "\r?\n" | Where-Object { $_ -and $_ -notmatch 'service\.log:|UNCONFIRMED' }) {
        $line = Format-BaselineLine $line
        if ($line.Length -gt 160) { $line = $line.Substring(0, 160) + '...' }
        Write-Host "  $line" -ForegroundColor DarkGray
    }
}

function Save-Inputs {
    New-Item -ItemType Directory -Force -Path $MsiDir | Out-Null
    if (-not $script:Source) {
        $script:Source = Join-Path $WorkDir 'src'
        Remove-OwnFolder $script:Source $WorkDir
        Say 'getting the scripts of the tested commit'
        Assert-Run (Invoke-Timed 'git.exe' "clone --quiet https://github.com/$Repository `"$script:Source`"" 300) 'git clone'
        Assert-Run (Invoke-Timed 'git.exe' "-C `"$script:Source`" checkout --quiet $Commit" 60) 'git checkout'
    }
    $baseline = Join-Path $MsiDir $BaselineName
    if (-not (Test-Path -LiteralPath $baseline)) {
        Say "downloading the released $BaselineName"
        Assert-Run (Invoke-Timed 'gh.exe' "release download v$BaselineVersion --repo $Repository --pattern $BaselineName --dir `"$MsiDir`"" 300) 'gh release download (is gh signed in? gh auth status)'
    }
    Assert-Hash $baseline $BaselineHash
    if (-not $FixedMsi) {
        Say "downloading the test build of run $RunId"
        $download = Join-Path $WorkDir 'run'
        Remove-OwnFolder $download $WorkDir
        Assert-Run (Invoke-Timed 'gh.exe' "run download $RunId --repo $Repository --name dist --dir `"$download`"" 300) 'gh run download'
        Assert-Hash (Join-Path $download $FixedName) $FixedHash
        Copy-Item -LiteralPath (Join-Path $download $FixedName) -Destination $MsiDir -Force
    }
    Say 'checksums are right'
}

function Get-Policies {
    $keys = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices', 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices'
    $lines = @()
    foreach ($key in $keys | Where-Object { Test-Path $_ }) {
        foreach ($item in @(Get-Item $key) + @(Get-ChildItem $key -Recurse)) {
            foreach ($name in $item.GetValueNames()) { $lines += "policy $($item.Name)\$name = $($item.GetValue($name))" }
        }
    }
    $fve = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Policies\Microsoft\FVE' -ErrorAction SilentlyContinue
    if ($fve -and $fve.PSObject.Properties['RDVDenyWriteAccess']) { $lines += "policy FVE RDVDenyWriteAccess = $($fve.RDVDenyWriteAccess)" }
    if (-not $lines) { $lines = @('policy: none for removable drives is set on this PC') }
    return $lines
}

# Writes the log next to this script, without names, and sends it. Returns $true when it is there.
function Send-Log([string[]]$Lines) {
    $names = Get-PrivateNames
    $text = ConvertTo-Scrubbed (($Lines -join "`n") + "`n") $names $env:USERPROFILE
    $found = @(Find-Private $text $names)
    if ($found.Count -gt 0) {
        Say "the log still holds names ($($found.Count)); it is not sent"
        return $false
    }
    $log = Join-Path $PSScriptRoot 'pc-check.log'
    [IO.File]::WriteAllText($log, $text, (New-Object Text.UTF8Encoding($false)))
    # This file is five folders below the root of the repository that sends it.
    $root = $PSScriptRoot
    foreach ($level in 1..5) { $root = Split-Path -Parent $root }
    $loopDoc = Join-Path $root 'bin\loop-doc.mjs'
    if (-not (Test-Path -LiteralPath $loopDoc)) { Say "no sender here, so not sent: $log"; return $false }
    $relative = $log.Substring($root.TrimEnd('\').Length + 1).Replace('\', '/')
    $arguments = "`"$loopDoc`" -m `"docs: log of the PC check`" $relative"
    try {
        if (Get-Command node.exe -ErrorAction SilentlyContinue) { $result = Invoke-Timed 'node.exe' $arguments 180 $root }
        else { $result = Invoke-Timed 'mise.exe' "exec -- node $arguments" 180 $root }
        Assert-Run $result 'loop-doc'
        Say 'log sent'
        return $true
    } catch {
        Say "log written but not sent: $($_.Exception.Message)"
        return $false
    }
}

function Invoke-Check {
    $state = Get-MachineState
    $reason = Get-StopReason $state $Rehearse.IsPresent
    if ($reason) {
        Say 'nothing was changed'
        return "FAIL $reason"
    }
    $before = Get-VaultVersion
    # An earlier run that did not finish had the released version before it.
    if ($state.Unfinished -and (Test-Path -LiteralPath $RestoreRecord) -and (Get-Content -LiteralPath $RestoreRecord -Raw | ConvertFrom-Json).restore) { $before = $BaselineVersion }
    elseif ($state.Unfinished) { $before = '' }
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    # A check that failed kept its folder: whether the person had made the vault there is worth knowing.
    if (Test-Path -LiteralPath $HandDir) {
        $list = @(Get-ChildItem -LiteralPath (Join-Path $HandDir 'appdata') -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
        $files = @(Get-ChildItem -LiteralPath (Join-Path $HandDir 'home') -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name) $($_.Length)" })
        Note "steps of the earlier check: list files: $(if ($list) { $list -join ', ' } else { 'none' }); vault files: $(if ($files) { $files -join ', ' } else { 'none' })"
    }
    Remove-OwnFolder $HandDir $WorkDir
    Remove-OwnFolder (Join-Path $WorkDir 'evidence') $WorkDir
    New-Item -ItemType Directory -Force -Path "$HandDir\appdata", "$HandDir\home" | Out-Null
    foreach ($old in $WorkerOut, "$WorkerOut.err", "$WorkerOut.cleanup", $WorkerExit, $RunLog, $CleanupLog) {
        Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
    }
    Say "vvault installed now: $(if ($before) { $before } else { 'none' })"
    Save-Inputs
    # A vault may have been turned on while this downloaded.
    $reason = Get-StopReason (Get-MachineState) $Rehearse.IsPresent
    if ($reason) { Say 'nothing was changed'; return "FAIL $reason" }

    $start = [int64]([DateTime]::UtcNow - (New-Object DateTime 1970, 1, 1)).TotalSeconds
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Worker -Source `"$script:Source`" -WorkDir `"$WorkDir`" -OwnerPid $PID -OwnerSid $sid"
    if ($FixedMsi) { $arguments += " -FixedMsi `"$FixedMsi`"" }
    if ($CleanupOnly) { $arguments += ' -CleanupOnly' }
    if ($Only) { $arguments += " -Only $Only" }
    Say 'ACCEPT THE ADMIN PROMPT of Windows now'
    try { $admin = Start-Process -FilePath $PowerShellExe -Verb RunAs -WindowStyle Hidden -ArgumentList $arguments -PassThru }
    catch { return 'FAIL admin-prompt: it was not accepted; nothing was changed' }
    $alive = { -not (Test-Path -LiteralPath $WorkerExit) -and -not $admin.HasExited }

    $clock = [Diagnostics.Stopwatch]::StartNew()
    $stepped = $false
    while (& $alive) {
        if ($clock.Elapsed.TotalMinutes -ge 130) { return 'FAIL time: the part with admin rights still runs after 130 minutes. Restart Windows, then run this again' }
        Show-Progress
        if (-not $stepped -and (Test-Path -LiteralPath (Join-Path $HandDir 'installed'))) {
            $stepped = $true
            Invoke-Steps $alive
        }
        Start-Sleep -Seconds 3
    }
    Show-Progress

    $code = 1
    if (Test-Path -LiteralPath $WorkerExit) { $code = [int][IO.File]::ReadAllText($WorkerExit) }
    $errors = @(Get-Content -LiteralPath "$WorkerOut.err" -ErrorAction SilentlyContinue)
    foreach ($line in $errors) { Say $line }
    $after = Get-MachineState
    $left = @()
    foreach ($account in $after.TestAccounts) { $left += "account $account" }
    if (Test-Path -LiteralPath $RestoreRecord) { $left += 'a run that is not undone' }
    if ($after.VaultDisks -gt 0) { $left += 'a test vault that is still on (restart Windows)' }
    if ((Get-VaultVersion) -and -not $after.ServiceRuns) { $left += 'the service vvault does not run' }

    $lines = @(Get-Content -LiteralPath $RunLog -ErrorAction SilentlyContinue)
    if ($CleanupOnly) {
        if ($code -eq 0 -and -not $left -and (Get-VaultVersion) -eq $before) { return 'PASS' }
        return "FAIL cleanup ($($left -join ', '))"
    }
    $verdict = Get-Verdict $lines $code $before (Get-VaultVersion) $left $CaseSet $WithHand

    $service = @()
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $WorkDir 'evidence\service') -File -ErrorAction SilentlyContinue) {
        # Only lines of this run: a line starts with its time in seconds.
        $mine = @(Get-Content -LiteralPath $file.FullName | Where-Object { $_ -match '^(\d+) ' -and [int64]$Matches[1] -ge $start })
        $service += @($mine | Select-Object -Last 150 | ForEach-Object { "service.log $($file.BaseName): $_" })
    }
    $os = Get-CimInstance Win32_OperatingSystem
    $report = @("pc-check of commit $Commit, build of run $RunId", "Windows: $($os.Caption) $($os.Version), UTC offset $([TimeZoneInfo]::Local.BaseUtcOffset)",
        "vvault before: '$before', after: '$(Get-VaultVersion)'", "parts: $(if ($Only) { $Only } else { 'all' })", "verdict: $verdict")
    $report += Get-Policies
    $report += $errors
    $report += @(Get-Content -LiteralPath "$WorkerOut.cleanup" -ErrorAction SilentlyContinue)
    $report += @(Get-Content -LiteralPath $WorkerOut -ErrorAction SilentlyContinue | Where-Object { $_ -match '^(HANGS|evidence:|the run )' })
    $report += $script:Notes
    $report += $service
    # Last, so that the log ends as the run did.
    $report += $lines
    [void](Send-Log $report)

    if ($verdict -eq 'PASS') {
        try { Remove-OwnFolder $WorkDir $WorkDir } catch { Say $_.Exception.Message }
    } else {
        Say "kept for a look: $WorkDir"
        if ($verdict -like 'FAIL hand (*' -and -not $left) { Say 'only your steps are missing: run it again with -Only hand at the end of the command' }
        if ($left) { Say "left on this PC: $($left -join '; ')" } else { Say "nothing of the test is left; vvault installed: '$(Get-VaultVersion)'" }
    }
    return $verdict
}

# ---- self test -------------------------------------------------------------------------------------------------------

function Invoke-SelfTest {
    $script:failures = @()
    function Check([string]$Name, [bool]$Ok) {
        if ($Ok) { Write-Host "ok    $Name" } else { Write-Host "FAIL  $Name"; $script:failures += $Name }
    }
    function Throws([scriptblock]$Code) { try { & $Code; return $false } catch { return $true } }

    $clean = @{ PowerShellOk = $true; Elevated = $false; OldInstalled = $false; Versions = @('0.4.1'); VaultDisks = 0; WindowOpen = $false; Unfinished = $false }
    Check 'guard: a clean PC with 0.4.1 may start' ((Get-StopReason $clean $false) -eq '')
    foreach ($case in @(
            @{ Change = @{ VaultDisks = 1 }; Want = 'vault-on' }, @{ Change = @{ WindowOpen = $true }; Want = 'window-open' },
            @{ Change = @{ OldInstalled = $true }; Want = 'old-install' }, @{ Change = @{ Elevated = $true }; Want = 'elevated' },
            @{ Change = @{ PowerShellOk = $false }; Want = 'powershell' }, @{ Change = @{ Versions = @('0.4.0') }; Want = 'version' },
            @{ Change = @{ Versions = @('0.5.0') }; Want = 'version' })) {
        $state = $clean.Clone()
        foreach ($key in $case.Change.Keys) { $state[$key] = $case.Change[$key] }
        Check "guard: stops for $($case.Want) $($case.Change.Values)" ((Get-StopReason $state $false) -like "$($case.Want):*")
    }
    $state = $clean.Clone(); $state.Unfinished = $true; $state.Versions = @('0.5.0')
    Check 'guard: an unfinished run may leave the test build' ((Get-StopReason $state $false) -eq '')

    $good = @('[t] RESULT baseline RT-08 SAFE: x', '[t] RESULT baseline RT-16 ERROR: no --shared', '[t] hand: volume filesystem=exFAT bus=iSCSI closed=True',
        '[t] RESULT hand PASS') + @(1..5 | ForEach-Object { '[t] RESULT fixed RT-16 SAFE: x' }) + @('[t] RESULT fixed RT-08 SAFE: x', '[t] RESULT fixed RT-08 SAFE: x', '[t] RESULT fixed crash PASS x', '[t] done')
    Check 'verdict: a good log passes' ((Get-Verdict $good 0 '0.4.1' '0.4.1' @()) -eq 'PASS')
    Check 'verdict: the failed cases are named' ((Get-Verdict ($good + '[t] FAILED: RT-16 expected SAFE, got: VULNERABLE: x | smoke test: y') 1 '0.4.1' '0.4.1' @()) -like 'FAIL RT-16, smoke test*')
    Check 'verdict: an error in the first pass fails' ((Get-Verdict (@('[t] RESULT baseline RT-09 ERROR: x') + $good) 0 '0.4.1' '0.4.1' @()) -like 'FAIL baseline RT-09')
    Check 'screen: the released version has the defect only if its dead link was seen' ((Format-BaselineLine 'RESULT baseline crash FAIL ntfs, first off: off said ok and left the folder as a link') -like '*has this defect*' -and (Format-BaselineLine 'RESULT baseline crash FAIL ntfs, first on: the service did not start again in 120 s') -like '*another reason*' -and (Format-BaselineLine 'RESULT fixed crash FAIL x') -eq 'RESULT fixed crash FAIL x')
    Check 'verdict: the crash test must run, and its result on the released version is only noted' ((Get-Verdict @($good | Where-Object { $_ -notmatch 'crash' }) 0 '0.4.1' '0.4.1' @()) -like 'FAIL crash*' -and (Get-Verdict (@('[t] RESULT baseline crash FAIL x') + $good) 0 '0.4.1' '0.4.1' @()) -eq 'PASS')
    Check 'verdict: a missing shared case fails' ((Get-Verdict @($good | Select-Object -Skip 5) 0 '0.4.1' '0.4.1' @()) -like 'FAIL*')
    $shared = @($good | Where-Object { $_ -notmatch 'baseline|hand' })
    $shared = @($shared | Where-Object { $_ -notmatch 'RT-08' }) + @('[t] RESULT fixed RT-08 SAFE: x', '[t] RESULT fixed crash PASS x', '[t] done')
    $hand = @($good | Where-Object { $_ -match 'hand|done' })
    Check 'verdict: the shared cases alone pass, and only if asked for alone' ((Get-Verdict $shared 0 '0.4.1' '0.4.1' @() 'Shared' $false) -eq 'PASS' -and (Get-Verdict $shared 0 '0.4.1' '0.4.1' @()) -like 'FAIL*' -and (Get-Verdict $shared 0 '0.4.1' '0.4.1' @() 'Shared' $true) -like 'FAIL hand*')
    Check 'verdict: the steps alone pass, and only if asked for alone' ((Get-Verdict $hand 0 '0.4.1' '0.4.1' @() 'None' $true) -eq 'PASS' -and (Get-Verdict $hand 0 '0.4.1' '0.4.1' @()) -like 'FAIL*')
    Check 'verdict: steps that nobody did fail' ((Get-Verdict @('[t] RESULT hand SKIPPED x', '[t] FAILED: hand: SKIPPED nobody pressed Enter') 1 '0.4.1' '0.4.1' @()) -like 'FAIL hand*')
    Check 'steps: Enter starts them, and nobody there ends the wait' ((Wait-ForPerson 5 { $true }) -and -not (Wait-ForPerson 1 { $false }))
    Check 'verdict: no log fails' ((Get-Verdict @() 0 '0.4.1' '0.4.1' @()) -like 'FAIL*')
    Check 'verdict: an exit code fails' ((Get-Verdict $good 1 '0.4.1' '0.4.1' @()) -like 'FAIL run*')
    Check 'verdict: 0.4.1 not put back fails' ((Get-Verdict $good 0 '0.4.1' '' @()) -like 'FAIL restore*')
    Check 'verdict: a test account left fails' ((Get-Verdict $good 0 '0.4.1' '0.4.1' @('account vvrt-1')) -like 'FAIL cleanup*')

    $private = 'C:\Users\Jane Doe\x and C:\Users\other\y by DESKTOP-9\jane, S-1-5-21-11-22-33-1001 a@b.example, janet C:\Users\vvrt-1\z'
    $names = 'DESKTOP-9', 'jane'
    $scrubbed = ConvertTo-Scrubbed $private $names 'C:\Users\Jane Doe'
    Check 'log: names, folders, account numbers and addresses are taken out' (@(Find-Private $scrubbed $names).Count -eq 0 -and $scrubbed -notmatch 'Jane Doe|other|33-1001|b\.example')
    Check 'log: other words and test accounts stay' ($scrubbed -match 'janet' -and $scrubbed -match 'vvrt-1')
    Check 'log: a name that is left is found' (@(Find-Private $private $names).Count -gt 0)

    $root = Join-Path $env:TEMP ('vvault-pc-check-selftest-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path "$root\inner" | Out-Null
    try {
        [IO.File]::WriteAllText("$root\inner\file", 'x')
        Check 'delete: nothing outside the own folder' (Throws { Remove-OwnFolder $env:TEMP $root })
        Check 'delete: never drive V:' (Throws { Remove-OwnFolder 'V:\anything' $root })
        Check 'delete: not through ..' (Throws { Remove-OwnFolder "$root\..\other" $root })
        Check 'delete: only in a folder of this script' (Throws { Remove-OwnFolder $env:USERPROFILE $env:USERPROFILE })
        New-Item -ItemType Junction -Path "$root\inner\link" -Value $env:SystemRoot | Out-Null
        Check 'delete: not through a mounted vault or link' (Throws { Remove-OwnFolder "$root\inner" $root })
        [IO.Directory]::Delete("$root\inner\link")
        Check 'checksum: a wrong file is refused' (Throws { Assert-Hash "$root\inner\file" $BaselineHash })
        Check 'time limit: a program that hangs is ended' (Throws { Invoke-Timed $PowerShellExe '-NoProfile -Command Start-Sleep 30' 3 })
        Check 'time limit: a step that never happens ends' (Throws { Wait-Step 'nothing' 2 { $false } })
        Remove-OwnFolder "$root\inner" $root
        Check 'delete: an own folder goes' (-not (Test-Path "$root\inner"))
    } finally {
        Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    }

    $state = Get-MachineState
    Check 'this PC: the state reads without admin rights' ($state.VaultDisks -ge 0)
    Write-Host "      vvault installed: '$($state.Versions -join ',')', vaults on: $($state.VaultDisks), window open: $($state.WindowOpen), a run would stop: '$(Get-StopReason $state $false)'"

    # The runner's own guards: never V:, stops with a vault on, a window open or an old install, restore record.
    $work = $WorkDir
    $made = -not $script:Source
    try {
        if ($made) {
            $work = Join-Path $env:TEMP ('vvault-pc-check-src-' + [Guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $work | Out-Null
            $script:Source = Join-Path $work 'src'
            Assert-Run (Invoke-Timed 'git.exe' "clone --quiet https://github.com/$Repository `"$script:Source`"" 300) 'git clone'
            Assert-Run (Invoke-Timed 'git.exe' "-C `"$script:Source`" checkout --quiet $Commit" 60) 'git checkout'
        }
        $runner = Invoke-Timed $PowerShellExe "-NoProfile -ExecutionPolicy Bypass -File `"$script:Source\scripts\redteam\run-elevated.ps1`" -SelfTest" 600
        Check 'the test runner passes its own self test' ($runner.Exit -eq 0)
        if ($runner.Exit -ne 0) { Write-Host $runner.Output }
    } catch {
        Check "the test runner's self test: $($_.Exception.Message)" $false
    } finally {
        if ($made -and (Test-Path -LiteralPath $work)) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    }
    if ($script:failures) { return "FAIL selftest ($($script:failures -join '; '))" }
    return 'PASS'
}

# ---- main ------------------------------------------------------------------------------------------------------------

if ($Worker) { Invoke-Worker }
try {
    if ($SelfTest) { $verdict = Invoke-SelfTest }
    else { $verdict = Invoke-Check }
} catch {
    $verdict = "FAIL script: $($_.Exception.Message)"
}
Write-Host $verdict
if ($verdict -eq 'PASS') { exit 0 }
exit 1
