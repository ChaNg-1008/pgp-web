# Incremental fix3 -> fix4 (short tag pgp-adv7-s430-fix4) for advtoggle7.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix4; never touches pp_device_material.h.
# fix4: Serial.begin exactly once (ppUpgradeBegin), BootStage no longer
# re-begins USB CDC or flushes unconditionally, and a 100 ms software
# timer answers Serial STATUS until the first loop tick even if boot
# stalls after setup_services. Advertising OFF stays non-scannable.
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
  if (Test-Path -LiteralPath ($f + '.bak-fix4')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix4')"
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
Replace-Exact 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle7-webstats-sleepdedupe-sleep430-fix3' 'pgp-adv7-s430-fix4'
Replace-Exact "  Serial.begin(115200);`n  Serial.println(`"PGP boot stage: setup entered`");`n  Serial.flush();`n  bootResetReason = NRF_POWER->RESETREAS;`n  NRF_POWER->RESETREAS = bootResetReason;`n  ppUpgradeBegin(makeUpgradeCallbacks());`n  ppUpgradeBootStage(`"before original boot sequence`");" "  bootResetReason = NRF_POWER->RESETREAS;`n  NRF_POWER->RESETREAS = bootResetReason;`n  ppUpgradeBegin(makeUpgradeCallbacks());`n  ppUpgradeBootStage(`"setup entered`");`n  ppUpgradeBootStage(`"before original boot sequence`");"
Replace-Exact "    Serial.println(`"Bluetooth advertising blocked by low battery`");`n  }`n  if (!advertisingEnabled) {" "    Serial.println(`"Bluetooth advertising blocked by low battery`");`n  }`n  ppUpgradeBootStage(`"start advertising: before adv branch`");`n  if (!advertisingEnabled) {"
Replace-Exact '  ppStartAdvertising(makeBleAdvertisingConfig());' "  ppUpgradeBootStage(`"start advertising: before ppStartAdvertising`");`n  ppStartAdvertising(makeBleAdvertisingConfig());`n  ppUpgradeBootStage(`"start advertising: ppStartAdvertising returned`");"
Replace-Exact '    Serial.println("Bluetooth advertising OFF (press RES once to turn on)");' "    ppUpgradeBootStage(`"start advertising: adv OFF branch, staying non-scannable`");`n    Serial.println(`"Bluetooth advertising OFF (press RES once to turn on)`");"
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix4')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($Files.Ino,$Contents,$Utf8NoBom)
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix4 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix4. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix4, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: expect start advertising stages, then loop running; send STATUS.'
