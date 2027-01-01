# Incremental fix1 -> fix2 for advtoggle7 sleep430.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
# Build the non-ASCII path segments from code points (ASCII script).
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
$UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
$UpgradeH = Join-Path $SketchDir 'pp_plusplus_upgrade.h'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
$SrcH = Join-Path $SrcDir 'pp_plusplus_upgrade.h'
foreach ($f in @($Ino,$UpgradeCpp,$UpgradeH,$SrcCpp,$SrcH)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
}
$Text = [IO.File]::ReadAllText($Ino)
$OldTag = 'advtoggle7-webstats-sleepdedupe-sleep430-fix1'
$NewTag = 'advtoggle7-webstats-sleepdedupe-sleep430-fix2'
$OldLoop = "  ppRunMainLoopTick(makeAppLoopRefs());`n  ppUpgradeLoop();"
$NewLoop = "  ppUpgradeLoop();`n  ppRunMainLoopTick(makeAppLoopRefs());"
if (([regex]::Matches($Text,[regex]::Escape($OldTag))).Count -ne 1) {
  throw 'Build tag fix1 not found exactly once; refusing to write.'
}
if (([regex]::Matches($Text,[regex]::Escape($OldLoop))).Count -ne 1) {
  throw 'fix1 loop order not found exactly once; refusing to write.'
}
foreach ($f in @($Ino,$UpgradeCpp,$UpgradeH)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix2') -Force
}
$Text = $Text.Replace($OldTag,$NewTag).Replace($OldLoop,$NewLoop)
[IO.File]::WriteAllText($Ino,$Text)
Copy-Item -LiteralPath $SrcCpp -Destination $UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $UpgradeH -Force
Write-Host 'advtoggle7 sleep430-fix2 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix2. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag sleep430-fix2, upload Seeed XIAO nRF52840 + S140 7.3.0.'
