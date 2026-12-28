# Finding: RT-16
# Accounts: members=1 outsiders=1
# Expect: SAFE
#
# The service is killed while it has changed Windows' setting for new volumes and marked the vault's volume. SAFE only if
# both are back once the service runs again, and the vault then turns on, closed.
param([hashtable]$Rig)
. (Join-Path $PSScriptRoot 'shared-vault.ps1') -Rig $Rig

$name = 'rtsharedcrash'
$mount = Get-Mount $name
$turningOn = $false
try {
    $before = Get-Setting
    New-SharedVault $name
    $script:step = 'the service is killed while the setting is changed'
    $turningOn = $true
    Start-Background $owner 'crash' "`$env:APPDATA = '$app'; `$env:USERPROFILE = '$homeDir'; 'dummy-pass' | & '$exe' on $name --password-stdin --json 2>&1"
    $service = (Get-CimInstance Win32_Service -Filter "Name='vvault'").ProcessId
    $deadline = (Get-Date).AddSeconds(60)
    # $null when the value is not there, which is so by default on some Windows.
    while ([Microsoft.Win32.Registry]::GetValue($storageKey.Replace('HKLM:', 'HKEY_LOCAL_MACHINE'), 'HotplugSecureOpen', $null) -ne 1) { if ((Get-Date) -ge $deadline) { return 'ERROR: the service never changed the setting' } }
    Stop-Process -Id $service -Force
    $left = Get-Setting
    Write-Log "RT-16 crash | settings before: $(Format-Setting $before)"
    Write-Log "RT-16 crash | settings when the service was killed: $(Format-Setting $left)"
    [void](Receive-Background $owner 'crash')
    $turningOn = $false
    $script:step = 'the service starts again'
    Wait-For 'the service ends' { (Get-CimInstance Win32_Service -Filter "Name='vvault'").ProcessId -ne $service }
    # By itself: its installer asks Windows for that.
    Wait-For 'the service runs' { [IO.Directory]::GetFiles('\\.\pipe\') -contains '\\.\pipe\vvault' }
    Wait-For 'the setting is back' { (Get-Setting) -eq $before } 20
    Write-Log 'RT-16 crash | the settings are back after the next start'
    if ($left -eq $before) { return 'ERROR: the service was killed too late, so nothing is proven' }
    $script:step = 'on after the crash'
    Invoke-Vault "on $name --password-stdin"
    if (-not (Test-Closed (Get-VaultVolume $mount))) { return 'VULNERABLE: the volume is not closed after the crash' }
    return 'SAFE: the service was killed with its setting in place; the next start put back what was there before'
} catch {
    return Get-CaseError $_
} finally {
    # It would turn the vault on after the clean-up.
    if ($turningOn) { try { [void](Receive-Background $owner 'crash') } catch {} }
    Remove-Vaults $name
}
