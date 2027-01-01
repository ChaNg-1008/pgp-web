# Incremental fix7 -> fix8 (short tag pgp-adv7-s430-fix8) for advtoggle7.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix8; never touches pp_device_material.h.
# fix7 on-device: web=off, LED off while connected, fresh pair OK,
# normal disconnect armed sleep, but reconnect still stalled after
# auth24/25 visible blob + compact ServiceD arm until the app asked
# to initialize. So the web GATT topology was NOT the cause.
# fix8 restores advtoggle6 connection behavior exactly:
#  - connection preferences no longer overwritten (original GAP/PPCP
#    values stand; power-profile conn tuning disabled for now)
#  - no periodic battery ADC / status publish / LittleFS stats save
#    during a game connection (deferred until disconnected)
#  - disconnect stats save moved out of the BLE callback to the loop
#  - LED GPIO driven only on state change, off while connected
#  - Bluefruit.autoConnLed(false) called once, not every loop tick
#  - original main loop tick runs before the upgrade loop again
# Kept: sleep430/dedupe, 120 s adv, adv OFF non-scannable, Serial
# STATUS, WEB ON gated registration, LED off while connected.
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
  if (Test-Path -LiteralPath ($f + '.bak-fix8')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix8')"
  }
}
# Validate the sketch really is fix7 before overwriting anything.
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
foreach ($Marker in @('gWebRegistrationAttempted','WEB ON',
                      'setConnInterval(6, 24)')) {
  if (-not $SketchCpp.Contains($Marker)) {
    throw "Sketch pp_plusplus_upgrade.cpp is not fix7 (missing: $Marker). No files written."
  }
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix8: deliberately a no-op','gPendingStatsSave',
                      'no periodic upgrade work during a game connection')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix8 (missing: $Marker). No files written."
  }
}
$script:Contents = [IO.File]::ReadAllText($Files.Ino).Replace("`r`n","`n")
function Replace-Exact {
  param([string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents,[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "Ino expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents = $script:Contents.Replace($Old,$New)
}
Replace-Exact 'pgp-adv7-s430-fix7' 'pgp-adv7-s430-fix8'
# autoConnLed(false) once instead of every loop tick (advtoggle6 did
# it in the 5 s status block that advtoggle7 removed).
Replace-Exact "  // Periodic status printing removed; use Serial STATUS or Web Bluetooth.`n  Bluefruit.autoConnLed(false);" "  // Periodic status printing removed; use Serial STATUS or Web Bluetooth.`n  static bool autoConnLedDisabled = false;`n  if (!autoConnLedDisabled) {`n    autoConnLedDisabled = true;`n    Bluefruit.autoConnLed(false);`n  }"
# Original main tick first again, upgrade loop after it.
Replace-Exact "  ppUpgradeLoop();`n  ppRunMainLoopTick(makeAppLoopRefs());`n  processAdvertisingTimeout();" "  ppRunMainLoopTick(makeAppLoopRefs());`n  processAdvertisingTimeout();`n  ppUpgradeLoop();"
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix8')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($Files.Ino,$script:Contents,$Utf8NoBom)
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix8 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix8. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix8, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: STATUS must show web=off and sleepActualTargetMin=430.'
Write-Host 'Test: fresh pair once if prompted, normal disconnect, reconnect must NOT ask to initialize.'
