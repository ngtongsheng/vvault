# Dot-sourced by hand-test.ps1 and cases/shared-vault.ps1: the volume behind a vault's folder, asked from the folder and
# the volume themselves. Not from Get-Partition: on one Windows 11 its AccessPaths no longer named the folder after the
# disk had been offline and online.
if (-not ('VaultNative' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'cases\shared-attack.cs') }

# The volume GUID path without a backslash at the end. Throws if the folder leads to no volume.
function Get-VolumeGuid([string]$Path) {
    try { return [VaultNative]::VolumeOf("$($Path.TrimEnd('\'))\").TrimEnd('\') }
    catch { throw "the vault's folder leads to no volume: $($_.Exception.GetBaseException().Message)" }
}

function Test-LeadsTo([string]$Path, [string]$Guid) {
    try { return (Get-VolumeGuid $Path) -eq $Guid -and [IO.Directory]::Exists("$($Path.TrimEnd('\'))\") } catch { return $false }
}

# 'folder', 'link' (a mounted vault is one, and so is what is left of it) or 'missing'.
function Get-FolderKind([string]$Path) {
    try { $attributes = [IO.File]::GetAttributes($Path.TrimEnd('\')) } catch { return 'missing' }
    if ($attributes -band [IO.FileAttributes]::ReparsePoint) { return 'link' }
    return 'folder'
}

# Everything about a volume that explains a failure, on one line. Never throws; account numbers are left out.
function Get-VolumeState([string]$Guid, [string]$Mount, [int]$Disk = -1) {
    $ask = { param([scriptblock]$Question) try { "$(& $Question)" } catch { "? ($($_.Exception.GetBaseException().Message.Trim()))" } }
    $facts = [ordered]@{
        'volume' = $Guid
        'disk,partition' = & $ask { [VaultNative]::DiskAndPartition($Guid) -join ',' }
        'filesystem' = & $ask { [VaultNative]::FileSystem("$Guid\") }
        'opens' = & $ask { [IO.Directory]::Exists("$Guid\") }
        'folder' = Get-FolderKind $Mount
        'folder leads to' = & $ask { $to = Get-VolumeGuid $Mount; if ($to -eq $Guid) { 'the volume' } else { $to } }
        'folder opens' = & $ask { [IO.Directory]::Exists("$Mount\") }
        'list' = & $ask { [IO.File]::GetAccessControl($Guid).Sddl -replace 'S-1-5-21(-\d+)+', 'S-1-5-21-x' }
    }
    if ($Disk -lt 0) { try { $Disk = [VaultNative]::DiskAndPartition($Guid)[0] } catch {} }
    if ($Disk -ge 0) {
        $facts['disk state'] = & $ask { $d = Get-Disk -Number $Disk -ErrorAction Stop; "$($d.OperationalStatus), offline=$($d.IsOffline), $($d.PartitionStyle), $($d.BusType)" }
        $facts['AccessPaths'] = & $ask { @(Get-Partition -DiskNumber $Disk -ErrorAction Stop | ForEach-Object { "$($_.PartitionNumber): $($_.AccessPaths -join ' ')" }) -join '; ' }
    }
    $text = @($facts.Keys | ForEach-Object { "$_=$($facts[$_])" }) -join ' | '
    if ($Mount) { $text = $text.Replace($Mount, '<folder>') }
    return $text -replace '\s+', ' '
}

# For the rehearsal: takes the folder out of the list that Get-Partition shows; the folder still leads to the volume.
function Hide-AccessPath([string]$Mount, [string]$Guid, [int]$Disk) {
    $target = '\??\' + $Guid.Substring(4)
    $errors = @()
    foreach ($source in "\DosDevices\$Mount", "\DosDevices\$Mount\", "\??\$Mount", "\??\$Mount\") {
        try { [VaultNative]::Forget($source, $target) } catch { $errors += $_.Exception.GetBaseException().Message }
        Update-HostStorageCache
        if (@(Get-Partition -DiskNumber $Disk | Where-Object { $_.AccessPaths -contains "$Mount\" }).Count -eq 0) { return }
    }
    throw "rehearsal: Windows still lists the folder: $($errors -join '; ')"
}
