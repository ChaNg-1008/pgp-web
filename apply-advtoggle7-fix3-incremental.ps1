# Incremental fix2 -> fix3 for advtoggle7 sleep430.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix3; never touches pp_device_material.h.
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
}
$Contents = @{}
foreach ($k in @('Ino','Lifecycle')) {
  $Contents[$k] = [IO.File]::ReadAllText($Files[$k]).Replace("`r`n","`n")
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'advtoggle7-webstats-sleepdedupe-sleep430-fix2' 'advtoggle7-webstats-sleepdedupe-sleep430-fix3'
Replace-Exact 'Ino' "  bootResetReason = NRF_POWER->RESETREAS;`n  NRF_POWER->RESETREAS = bootResetReason;`n  ppUpgradeBegin(makeUpgradeCallbacks());`n  ppRunBootSequence(makeAppBootRefs());" "  Serial.begin(115200);`n  Serial.println(`"PGP boot stage: setup entered`");`n  Serial.flush();`n  bootResetReason = NRF_POWER->RESETREAS;`n  NRF_POWER->RESETREAS = bootResetReason;`n  ppUpgradeBegin(makeUpgradeCallbacks());`n  ppUpgradeBootStage(`"before original boot sequence`");`n  ppRunBootSequence(makeAppBootRefs());`n  ppUpgradeBootStage(`"original boot sequence returned; entering loop`");"
Replace-Exact 'Ino' "  ppSetupPokemonGoPlusTopology(makeBleTopologyRefs(), makeBleSetupCallbacks());`n  ppUpgradeSetupServices();" "  ppUpgradeBootStage(`"setup services: before Pokemon topology`");`n  ppSetupPokemonGoPlusTopology(makeBleTopologyRefs(), makeBleSetupCallbacks());`n  ppUpgradeBootStage(`"setup services: Pokemon topology done`");`n  ppUpgradeSetupServices();`n  ppUpgradeBootStage(`"setup services: upgrade services done`");"
Replace-Exact 'Ino' "  ppConfigureGapPreferences(makeBleGapPreferenceConfig());`n  ppUpgradeApplyConnectionPreferences();" "  ppUpgradeBootStage(`"gap preferences: before`");`n  ppConfigureGapPreferences(makeBleGapPreferenceConfig());`n  ppUpgradeBootStage(`"gap preferences: applying upgrade preferences`");`n  ppUpgradeApplyConnectionPreferences();`n  ppUpgradeBootStage(`"gap preferences: done`");"
Replace-Exact 'Ino' "  initializeAdvertisingToggle();`n  if (advertisingEnabled && ppUpgradeLowBattery()) {" "  ppUpgradeBootStage(`"start advertising: initialize toggle`");`n  initializeAdvertisingToggle();`n  ppUpgradeBootStage(advertisingEnabled ? `"start advertising: toggle ON`" : `"start advertising: toggle OFF (staying non-scannable)`");`n  if (advertisingEnabled && ppUpgradeLowBattery()) {"
Replace-Exact 'Lifecycle' 'Bluefruit.configUuid128Count(48);' "ppUpgradeBootStage(`"lifecycle: config UUID128 count`");`n  Bluefruit.configUuid128Count(48);"
Replace-Exact 'Lifecycle' 'Bluefruit.configAttrTableSize(10240);' "ppUpgradeBootStage(`"lifecycle: config attr table`");`n  Bluefruit.configAttrTableSize(10240);`n  ppUpgradeBootStage(`"lifecycle: BLE config done`");"
Replace-Exact 'Lifecycle' "  Serial.println(*refs.persistentStoreReady ? `"true`" : `"false`");`n  ppUpgradeReloadPersistent();" "  Serial.println(*refs.persistentStoreReady ? `"true`" : `"false`");`n  ppUpgradeBootStage(`"lifecycle: persistent store ready; reloading upgrade data`");`n  ppUpgradeReloadPersistent();`n  ppUpgradeBootStage(`"lifecycle: upgrade data reload returned`");"
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix3') -Force
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($Files.Ino,$Contents.Ino,$Utf8NoBom)
[IO.File]::WriteAllText($Files.Lifecycle,$Contents.Lifecycle,$Utf8NoBom)
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'advtoggle7 sleep430-fix3 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix3. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag sleep430-fix3, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: copy every PGP boot stage line, then send STATUS.'
