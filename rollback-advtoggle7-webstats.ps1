$ErrorActionPreference = 'Stop'

$ChineseFolder = -join ([char[]](0x539F, 0x59CB, 0x6A94, 0x6848))
$Root = Join-Path 'C:\Users\Dennis\Downloads\XA' $ChineseFolder
$Root = Join-Path $Root 'OK\pgpemu_nrf52_plusplus_exp'
$BackupSuffix = '.bak-advtoggle7'
$ManifestPath = Join-Path $Root '.advtoggle7-manifest.txt'
$ModifiedFiles = @(
    'pgpemu_nrf52_plusplus_exp.ino',
    'pp_app_lifecycle.cpp',
    'pp_button_runtime.cpp',
    'pp_ble_refs.h',
    'pp_sleep_policy.cpp',
    'pp_sleep_export.cpp',
    'pp_sleep_export.h',
    'pp_protocol_data.h',
    'pp_device_material.cpp'
)
$NewFiles = @(
    'pp_plusplus_upgrade.h',
    'pp_plusplus_upgrade.cpp',
    'pp_identity_profile.h',
    'pp_device_material_slot2.template.h'
)

foreach ($Name in $ModifiedFiles) {
    $Backup = Join-Path $Root ($Name + $BackupSuffix)
    if (-not (Test-Path -LiteralPath $Backup)) {
        throw "Backup missing; rollback stopped before changing files: $Backup"
    }
}
foreach ($Name in $ModifiedFiles) {
    $Path = Join-Path $Root $Name
    Copy-Item -LiteralPath ($Path + $BackupSuffix) -Destination $Path -Force
    Write-Host "Restored: $Name"
}
foreach ($Name in $NewFiles) {
    $Path = Join-Path $Root $Name
    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath $Path -Force
        Write-Host "Removed new file: $Name"
    }
}
if (Test-Path -LiteralPath $ManifestPath) {
    Remove-Item -LiteralPath $ManifestPath -Force
}
Write-Host 'Rollback complete. Re-upload the restored .ino to return to advtoggle6-nored-sleepnight.'
Write-Host 'Backups were kept. pp_device_material.h was not touched.'
Write-Host 'InternalFS /sleep_dedupe.bin was kept for a future advtoggle7 reflash.'
