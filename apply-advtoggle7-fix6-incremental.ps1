# Incremental fix5 -> fix6 (short tag pgp-adv7-s430-fix6) for advtoggle7.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix6; never touches pp_device_material.h.
# fix6: fix5 still stalled right after "setup services: upgrade services
# done" with no start-advertising stage and no loop. That gap is the
# boot-sequence calls between setup_services and start_advertising
# (Bluefruit.begin / persistent load / advertising setup). Prime
# suspect: configAttrTableSize 8192 -> 10240 (UUID128 40 -> 48) pushed
# SoftDevice RAM past the app RAM origin, so sd_ble_enable /
# Bluefruit.begin fails or faults there (fix4 timer task staying alive
# fits a main-task fault/wait). fix6 restores the proven 8192 attr
# table, UUID128 44 for the one new vendor base, defers upgrade GATT
# service registration to the first loop tick, and checks every
# begin() err code so a full attr table degrades the web service with
# a logged err instead of wedging boot. Advertising OFF stays
# non-scannable; adv ON timeout remains 120 s; sleep430/dedupe kept.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  Lifecycle = Join-Path $SketchDir 'pp_app_lifecycle.cpp'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
  UpgradeH = Join-Path $SketchDir 'pp_plusplus_upgrade.h'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
$SrcH = Join-Path $SrcDir 'pp_plusplus_upgrade.h'
foreach ($f in @($Files.Values) + @($SrcCpp,$SrcH)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix6')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix6')"
  }
}
$Contents = @{
  Ino = [IO.File]::ReadAllText($Files.Ino).Replace("`r`n","`n")
  Lifecycle = [IO.File]::ReadAllText($Files.Lifecycle).Replace("`r`n","`n")
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix5' 'pgp-adv7-s430-fix6'
Replace-Exact 'Lifecycle' 'Bluefruit.configUuid128Count(48);' 'Bluefruit.configUuid128Count(44);'
Replace-Exact 'Lifecycle' 'Bluefruit.configAttrTableSize(10240);' 'Bluefruit.configAttrTableSize(8192);'
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix6')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($Files.Ino,$Contents.Ino,$Utf8NoBom)
[IO.File]::WriteAllText($Files.Lifecycle,$Contents.Lifecycle,$Utf8NoBom)
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix6 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix6. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix6, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: expect start advertising stages, original boot sequence returned, loop running, upgrade begin err=0x0 lines; send STATUS.'
