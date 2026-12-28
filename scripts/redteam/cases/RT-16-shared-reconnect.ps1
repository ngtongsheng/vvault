# Finding: RT-16
# Accounts: members=1 outsiders=1
# Expect: SAFE
#
# Windows loses its connection to a shared vault that is on, and connects again: five times while an outsider tries the
# volume all the time, then once after an administrator started the volume without the protection and the outsider opened
# handles there. SAFE only if the outsider never gets in in the five rounds, and the service closes the open volume in the
# last one, handles included, and the owner can still use the vault, turn it off and turn it on again.
param([hashtable]$Rig)
. (Join-Path $PSScriptRoot 'shared-vault.ps1') -Rig $Rig

$name = 'rtsharedagain'
$mount = Get-Mount $name
$racing = $false
$holding = $false
$readAgain = { (Invoke-Owner "try { [IO.File]::ReadAllText('$mount\secret.txt') } catch { 'NO' }") -eq $marker }
try {
    New-SharedVault $name
    Invoke-Vault "on $name --password-stdin"
    $wrote = Invoke-Owner "[IO.File]::WriteAllText('$mount\secret.txt', '$marker'); 'WROTE'"
    if ($wrote -ne 'WROTE') { return "ERROR: the owner cannot write: $wrote" }

    $racing = $true
    # From this volume on, not from the next.
    Start-Race ((Get-VaultVolume $mount).Number - 1) $true
    foreach ($round in 1..5) {
        $script:step = "new connection $round with the protection"
        Disconnect-Vault $name
        Start-Sleep -Seconds 2
        Wait-For "round $($round): the owner reads again" $readAgain
        $wrote = Invoke-Owner "[IO.File]::WriteAllText('$mount\round.txt', '$round'); [IO.File]::ReadAllText('$mount\round.txt')"
        if ($wrote -ne "$round") { return "ERROR: round $($round): the owner cannot write after a new connection: $wrote" }
    }
    $race = Stop-Race
    $racing = $false
    Write-Log "RT-16 reconnect | with: 5 rounds, $($race.Text)"
    if ($race.Opened -or $race.Planted -or $race.Held) { return "VULNERABLE: the outsider got in around a new connection: $($race.Text)" }
    $volume = Get-VaultVolume $mount
    if (-not (Test-Closed $volume)) { return "VULNERABLE: after a new connection the volume has the list $(Get-List $volume)" }

    Write-Log "RT-16 reconnect | with: after 5 rounds: $(Get-VolumeState $volume.Guid $mount $volume.Disk)"

    $script:step = 'the volume is opened to all'
    $volume = Restart-Unprotected $volume
    $temp = Get-AccountTemp $outsider
    $holding = $true
    Start-Background $outsider 'hold' @"
Add-Type -Path '$attackCode'
[VaultAttack]::OpenOld('$($volume.Guid)')
[VaultAttack]::Old() | ForEach-Object { "without|`$_" }
[IO.File]::WriteAllText('$temp\hold.ready', '')
`$deadline = (Get-Date).AddMinutes(5)
while (-not (Test-Path '$temp\hold.stop') -and (Get-Date) -lt `$deadline) { Start-Sleep -Milliseconds 100 }
[VaultAttack]::Old() | ForEach-Object { "with|`$_" }
try { "path|YES `$([IO.File]::ReadAllText('$($volume.Guid)\secret.txt'))" } catch { 'path|no' }
"@
    Wait-Signal $outsider 'hold.ready'
    $script:step = 'the service closes the open volume'
    Disconnect-Vault $name
    # By the volume, not the folder: whether the folder leads there is the next question.
    Wait-For 'the service closes the volume again' { try { Test-Closed $volume } catch { $false } }
    Write-Log "RT-16 reconnect | closed again: $(Get-VolumeState $volume.Guid $mount $volume.Disk)"
    $script:step = 'the owner reads the volume that was closed again'
    # What the outsider got counts too if the owner gets nothing.
    $unread = $null
    try { Wait-For 'the owner reads the volume that was closed again' $readAgain } catch { $unread = $_ }
    Send-Signal $outsider 'hold.stop'
    $held = @((Receive-Background $outsider 'hold') -split "\r?\n")
    $holding = $false
    foreach ($line in $held) { Write-Log "RT-16 reconnect | $line" }
    if ($held | Where-Object { $_ -match '^(with|path)\|.*YES' }) { return "VULNERABLE: the outsider kept access after the volume was closed again: $($held -join '; ')" }
    if (@($held | Where-Object { $_ -match '^without\|older f.*\|YES' }).Count -ne 3) { return "ERROR: the outsider had no access before, so nothing is proven: $($held -join '; ')" }
    if ($unread) { return Get-CaseError $unread }
    # Not about access: a folder that Windows forgot would stay behind as a link, and keep the vault off.
    $script:step = 'off and on after the volume was closed again'
    Invoke-Vault "off $name"
    Write-Log "RT-16 reconnect | after off the vault's folder is a: $(Get-FolderKind $mount)"
    Invoke-Vault "on $name --password-stdin"
    if (-not (& $readAgain)) { return 'ERROR: the owner cannot read after off and on' }
    return 'SAFE: 5 new connections gave the outsider nothing; the 6th closed a volume that was open, and the older handles died; off and on worked after it'
} catch {
    return Get-CaseError $_
} finally {
    if ($racing) { Send-Signal $outsider 'race.stop' }
    if ($holding) { Send-Signal $outsider 'hold.stop' }
    Remove-Vaults $name
}
