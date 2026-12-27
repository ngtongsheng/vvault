# Temporary, gone with the owner's check on a real PC. Dot-sourced by run-elevated.ps1 (-HandFolder): installs the fixed
# build and serves the program that guides the person at the PC, which runs without admin rights and cannot look at a
# volume itself. The two talk through files in the folder: installed (here to there), check-<n> with a mount folder
# (there to here), answer-<n> (here to there), finished with PASS or FAIL (there to here).

# Is the volume at $Mount exFAT over iSCSI, and closed to all but SYSTEM, Administrators and $Sid?
function Test-HandVolume([string]$Mount, [string]$Sid) {
    $partition = Get-Partition | Where-Object { $_.AccessPaths -contains "$Mount\" } | Select-Object -First 1
    if (-not $partition) { return "no partition is mounted at the vault's folder" }
    $guid = $partition.AccessPaths | Where-Object { $_ -like '\\?\Volume*' } | Select-Object -First 1
    $system = (Get-Volume -Path $guid).FileSystem
    $bus = (Get-Disk -Number $partition.DiskNumber).BusType
    $list = [IO.File]::GetAccessControl($guid.TrimEnd('\')).Sddl
    # Windows writes some accounts short (LA for the built-in administrator), so write the expected list the same way.
    $wanted = New-Object Security.AccessControl.RawSecurityDescriptor("O:BAG:SYD:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;0x1301bf;;;$Sid)")
    $closed = $list -eq $wanted.GetSddlForm('All')
    Write-Log "hand: volume filesystem=$system bus=$bus closed=$closed"
    if ("$system" -ne 'exFAT' -or "$bus" -ne 'iSCSI') { return "the volume is $system on $bus, not exFAT on iSCSI" }
    if (-not $closed) { return "the volume has the list $list" }
    return 'OK'
}

# The vault the person made, if it is still on: off, with the list that is in the hand folder.
function Stop-HandVault([string]$Folder) {
    $script = "`$env:APPDATA = '$Folder\appdata'; `$env:USERPROFILE = '$Folder\home'; & '$Exe' off pccheck --json"
    try { [void](Invoke-AsAccount -Credential $null -ScriptText $script -WorkRoot (Join-Path $Folder 'off') -TimeoutSeconds 90) }
    catch { Write-Log "hand: off failed: $($_.Exception.Message)" }
}

# Returns the failures, none if the person's steps passed.
function Invoke-HandTest([string]$Folder, [int]$OwnerPid, [string]$Msi) {
    $failures = @()
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    try {
        Install-Build $Msi 'hand'
        [IO.File]::WriteAllText((Join-Path $Folder 'installed'), '')
        $finished = Join-Path $Folder 'finished'
        $deadline = (Get-Date).AddMinutes(40)
        $said = Get-Date
        $answered = 0
        while (-not (Test-Path -LiteralPath $finished)) {
            if ((Get-Date) -ge $deadline) { throw 'the steps were not finished in 40 minutes' }
            if ($OwnerPid -and -not (Get-Process -Id $OwnerPid -ErrorAction SilentlyContinue)) { throw 'the window that guides the steps was closed' }
            $request = Join-Path $Folder "check-$($answered + 1)"
            if (Test-Path -LiteralPath $request) {
                $answered++
                $mount = [IO.File]::ReadAllText($request)
                try { $answer = Test-HandVolume $mount $sid } catch { $answer = $_.Exception.Message }
                [IO.File]::WriteAllText((Join-Path $Folder "answer-$answered.part"), $answer)
                [IO.File]::Move((Join-Path $Folder "answer-$answered.part"), (Join-Path $Folder "answer-$answered"))
            }
            # The watcher of the run takes a silent log for a hang.
            if (((Get-Date) - $said).TotalSeconds -ge 60) { Write-Log 'hand: waiting for the steps at the PC'; $said = Get-Date }
            Start-Sleep -Milliseconds 500
        }
        # Written by another process, so give it a moment.
        Start-Sleep -Milliseconds 300
        $result = [IO.File]::ReadAllText($finished).Trim()
        Write-Log "RESULT hand $result"
        if ($result -notmatch '^PASS') { $failures += "hand: $result" }
    } catch {
        Write-Log "RESULT hand FAIL $($_.Exception.Message)"
        $failures += "hand: $($_.Exception.Message)"
    } finally {
        if ($script:InstallAttempted) {
            Stop-HandVault $Folder
            # No window was open before the run; an open one would keep the program's files from being removed.
            Get-Process -Name 'vvault-gui' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Uninstall-Build $Msi 'hand'
        }
    }
    return $failures
}
