# Incremental fix12 -> fix13 (short tag pgp-adv7-s430-fix13).
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix13; never touches
# pp_device_material.h. No files written on any mismatch.
# fix12 VERIFIED: pairing persists across power cycle
# (pairingStage=3), direct reconnect, sleep 7h10 + reward, dedupe.
# Root cause of fix6-fix10 stalls was InternalFS write failure,
# not web GATT. fix13 re-adds Web Bluetooth, gated:
#  - Boot topology = fix12 (web=off). Serial WEB ON while
#    disconnected registers the web GATT service; WEB OFF disables
#    web writes; reboot (RES) removes the service entirely.
#  - Web page: status/stats (RAM), sleep actual minutes 91-720
#    (default 430), ADV ON/OFF, clear pairing.
#  - Settings persist in ONE 16-byte file /web13_settings.bin,
#    written only on explicit save with no game session. No
#    stats/event files (InternalFS space was the root cause).
#  - Lifecycle disconnect tail regains the web-session branch: a
#    web connection never arms sleep or clears pairing.
#  - pp_sleep_export.cpp reads sleep minutes from the upgrade
#    accessor again (was hard-coded 430/533 in fix10/fix12).
#  - UUID128 count 40 -> 46 (web service + 4 characteristics);
#    attribute table stays the proven 8192.
#  - LED off while connected, dedupe, FS repair: unchanged.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  Lifecycle = Join-Path $SketchDir 'pp_app_lifecycle.cpp'
  SleepPolicy = Join-Path $SketchDir 'pp_sleep_policy.cpp'
  SleepExport = Join-Path $SketchDir 'pp_sleep_export.cpp'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
foreach ($f in @($Files.Values) + @($SrcCpp)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix13')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix13')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix10 diagnostic build: advtoggle6 exact game path')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not the fix10/fix12 stub. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix13: Web Bluetooth re-added on verified fix12',
                      'registerWebService',
                      'web13_settings.bin')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix13 (missing: $Marker). No files written."
  }
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix12')) {
  throw 'Sketch .ino is not fix12 (build tag missing). No files written.'
}
if (-not $script:Contents['Ino'].Contains('fix12RepairInternalFs();')) {
  throw 'Sketch .ino lacks fix12 FS repair. No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix12' 'pgp-adv7-s430-fix13'
# Lifecycle: UUID128 budget for web service, web-session tail.
Replace-Exact 'Lifecycle' 'Bluefruit.configUuid128Count(40);' 'Bluefruit.configUuid128Count(46);  // fix13: + web service/chars'
$OldDisconnectTail = @'
  if (*refs.pairingStage != PAIR_STAGE_AUTHENTICATED) {
    Serial.println("Disconnect before auth complete -> resetting to virgin pairable state");
    refs.resetUnpairedState();
  } else {
    *refs.persistentReconnectReady = true;
    refs.prepareReconnectSleepDataOnAuthenticatedDisconnect();
    refs.setManufacturerState(refs.manufacturerReconnectState);
    refreshBatteryLevel(refs, "authenticated disconnect");
    refs.refreshPairingExports(false);
  }
'@.TrimEnd()
$NewDisconnectTail = @'
  const bool webSession = ppUpgradeConsumeWebSession();
  const bool authenticated = *refs.pairingStage == PAIR_STAGE_AUTHENTICATED;
  ppUpgradeOnDisconnect(reason, authenticated && !webSession);
  if (webSession && !ppUpgradePairingResetRequested()) {
    // A Web Bluetooth settings session must not clear pairing or arm a
    // sleep record. Preserve the authenticated/reconnect state as-is.
    Serial.println("Web Bluetooth session ended; pairing and sleep state preserved");
  } else if (!authenticated) {
    Serial.println("Disconnect before auth complete -> resetting to virgin pairable state");
    refs.resetUnpairedState();
  } else {
    *refs.persistentReconnectReady = true;
    refs.prepareReconnectSleepDataOnAuthenticatedDisconnect();
    refs.setManufacturerState(refs.manufacturerReconnectState);
    refreshBatteryLevel(refs, "authenticated disconnect");
    refs.refreshPairingExports(false);
  }
'@.TrimEnd()
Replace-Exact 'Lifecycle' $OldDisconnectTail $NewDisconnectTail
# Sleep policy comment tag.
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix13, RAM-only dedupe).')
# Sleep export: adjustable minutes via accessor again.
Replace-Exact 'SleepExport' '#include "pp_sleep_export.h"' "#include `"pp_sleep_export.h`"`n#include `"pp_plusplus_upgrade.h`""
Replace-Exact 'SleepExport' '  const uint16_t targetActual = 430;  // fix10: fixed 7h10 actual sleep' '  const uint16_t targetActual = ppUpgradeSleepActualDurationMinutes();'
Replace-Exact 'SleepExport' '  const uint16_t targetWindow = 533;  // fix10: 430 + 103 awake difference' '  const uint16_t targetWindow = ppUpgradeSleepWindowMinutes();'
Replace-Exact 'SleepExport' '  Serial.print(430);' '  Serial.print(ppUpgradeSleepActualDurationMinutes());'
Replace-Exact 'SleepExport' '  Serial.print(533);' '  Serial.print(ppUpgradeSleepWindowMinutes());'
Replace-Exact 'SleepExport' "    gMockSleepState.runtimeAnchor -`n    (static_cast<uint32_t>(533) * 60U);" "    gMockSleepState.runtimeAnchor -`n    (static_cast<uint32_t>(ppUpgradeSleepWindowMinutes()) * 60U);"
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix13')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','Lifecycle','SleepPolicy','SleepExport')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix13 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix13. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix13, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'STATUS must show web=off pairingStage=3 sleepActualTargetMin=430.'
Write-Host 'Web test: game disconnected, Serial WEB ON, open web-bluetooth.html, connect, save sleep, disconnect.'
Write-Host 'Then ADV ON and reconnect Pokemon GO: must NOT ask to initialize.'
