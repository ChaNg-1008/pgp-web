# Incremental fix4 -> fix5 (short tag pgp-adv7-s430-fix5) for advtoggle7.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix5; never touches pp_device_material.h.
# fix5: ppUpgradeBegin no longer Serial.begin()s or starts a timer task
# that touches Serial during boot (fix4 STATUS answered from the timer
# while the main task never reached loop). BootStage only prints, no
# flush/processSerial. InternalFS reload and initial characteristic
# publish are deferred to the first loop tick. STATUS refreshes
# battery/USB (VBUS or open CDC) before printing. Advertising OFF
# stays non-scannable; adv ON timeout remains 120 s.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
  UpgradeH = Join-Path $SketchDir 'pp_plusplus_upgrade.h'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
$SrcH = Join-Path $SrcDir 'pp_plusplus_upgrade.h'
foreach ($f in @($Files.Values) + @($SrcCpp,$SrcH)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix5')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix5')"
  }
}
$Contents = [IO.File]::ReadAllText($Files.Ino).Replace("`r`n","`n")
function Replace-Exact {
  param([string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents,[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "Ino expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents = $script:Contents.Replace($Old,$New)
}
Replace-Exact 'pgp-adv7-s430-fix4' 'pgp-adv7-s430-fix5'
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix5')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($Files.Ino,$Contents,$Utf8NoBom)
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix5 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix5. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix5, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: expect start advertising stages, original boot sequence returned, loop running; send STATUS.'
