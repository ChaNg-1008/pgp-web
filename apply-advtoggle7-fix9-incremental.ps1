# Incremental fix8 -> fix9 (short tag pgp-adv7-s430-fix9) for advtoggle7.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix9; never touches pp_device_material.h.
# fix8 on-device: web=off, STATUS OK, fresh pair needs initialize
# twice, normal disconnect/reconnect still stalls after auth25 and
# asks to initialize. Web GATT topology (fix7) and connection
# preferences / periodic work (fix8) are ruled out. fix9 is a bundle
# bisect: the whole game path goes back to advtoggle6-equivalent.
#  - configUuid128Count 44 -> 40 (original value; WEB ON registration
#    is still gated behind Serial WEB ON but may now fail soft with a
#    logged err if the original 40 vendor UUIDs are all in use --
#    that is acceptable for this diagnostic build, reboot after)
#  - advertising interval back to REAL_PLUSPLUS_ADV_INTERVAL_UNITS
#    (power-profile interval substitution removed)
#  - upgradeSetAdvertising no longer calls restartOnDisconnect(false)
#  - upgrade loop completely inert during a game connection: no
#    Serial processing, no watchdog (never started), no periodic
#    work; Serial commands work while disconnected / web session
#  - battery ADC disabled (STATUS battery_mV=0, no SAADC reconfig)
#  - boot-stage Serial prints retired (they also ran in the
#    disconnect -> start_advertising path every reconnect cycle)
#  - connect/disconnect/pairing-reset/advertising callbacks do no
#    stats, event, InternalFS, or Serial work
#  - button classify = exact advtoggle6 mapping (no 3 s dedupe, no
#    outcome stats, no steady-color press), catch strategy forced
#    always-press, press delay forced 0
#  - boot reload loads settings + sleep dedupe only (no stats file)
# Kept: sleep430/dedupe, 120 s adv, adv OFF non-scannable, Serial
# STATUS (disconnected), WEB ON gated registration, LED off while
# connected. If fix9 reconnects, features are re-enabled one at a
# time. If it still stalls, next suspects are sleep430/dedupe
# themselves, the button-runtime restructure, and code/RAM size.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  Lifecycle = Join-Path $SketchDir 'pp_app_lifecycle.cpp'
  BleRefs = Join-Path $SketchDir 'pp_ble_refs.h'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
  UpgradeH = Join-Path $SketchDir 'pp_plusplus_upgrade.h'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
$SrcH = Join-Path $SrcDir 'pp_plusplus_upgrade.h'
foreach ($f in @($Files.Values) + @($SrcCpp,$SrcH)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix9')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix9')"
  }
}
# Validate the sketch really is fix8 before overwriting anything.
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix8: deliberately a no-op','gPendingStatsSave',
                      'no periodic upgrade work during a game connection')) {
  if (-not $SketchCpp.Contains($Marker)) {
    throw "Sketch pp_plusplus_upgrade.cpp is not fix8 (missing: $Marker). No files written."
  }
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix9 bisect: completely inert during a game connection',
                      'fix9 bisect: exact advtoggle6 prompt mapping only',
                      'fix9 bisect: watchdog not started')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix9 (missing: $Marker). No files written."
  }
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix8' 'pgp-adv7-s430-fix9'
# upgradeSetAdvertising must not permanently disable restart-on-disconnect.
# The restart+stop pair occurs twice in the real sketch: the original
# advtoggle6 start_advertising OFF branch (kept) and upgradeSetAdvertising
# (removed here). The trailing else-if line makes this match unique.
Replace-Exact 'Ino' "    Bluefruit.Advertising.restartOnDisconnect(false);`n    Bluefruit.Advertising.stop();`n  } else if (activeConnHandle == BLE_CONN_HANDLE_INVALID) {" "    Bluefruit.Advertising.stop();`n  } else if (activeConnHandle == BLE_CONN_HANDLE_INVALID) {"
# Original SoftDevice vendor UUID count.
Replace-Exact 'Lifecycle' 'Bluefruit.configUuid128Count(44);' 'Bluefruit.configUuid128Count(40);'
# Original advertising interval constant.
Replace-Exact 'BleRefs' '    ppUpgradeAdvertisingIntervalUnits()' '    REAL_PLUSPLUS_ADV_INTERVAL_UNITS'
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix9')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','Lifecycle','BleRefs')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix9 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix9. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix9, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: send STATUS while disconnected (fix9 ignores Serial during a game connection); web=off, battery_mV=0, sleepActualTargetMin=430.'
Write-Host 'Test: fresh pair if prompted, normal disconnect, reconnect must NOT ask to initialize.'
