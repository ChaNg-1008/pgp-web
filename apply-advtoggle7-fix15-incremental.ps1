# Incremental fix14 -> fix15 (short tag pgp-adv7-s430-fix15).
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix15; never touches
# pp_device_material.h. No files written on any mismatch.
# fix15: WEB ON primary adv packet = flags + web UUID128 + short
# name "Pokemon" (30/31 bytes), full name in scan response, for
# iOS Bluefy picker. Catch stats (RAM, ACK-inferred), catch
# strategy ALL/NEW/OLD persisted in the existing 16-byte settings
# file (v2), battery mV, ADV remaining seconds via web status v2
# (52 bytes). LED forced off while adv off (deep-sleep lit LED).
# Button runtime regains stats/strategy hooks only; press timing
# and game path unchanged. Page: web-bluetooth.html v7.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  Button = Join-Path $SketchDir 'pp_button_runtime.cpp'
  SleepPolicy = Join-Path $SketchDir 'pp_sleep_policy.cpp'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
  UpgradeH = Join-Path $SketchDir 'pp_plusplus_upgrade.h'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
$SrcH = Join-Path $SrcDir 'pp_plusplus_upgrade.h'
foreach ($f in @($Files.Values) + @($SrcCpp,$SrcH)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix15')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix15')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix14: advertise web service UUID')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix14. No files written.'
}
if ($SketchCpp.Contains('fix15: name+UUID')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix15. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix15: name+UUID in primary web adv packet',
                      'kWebAdvData',
                      'ppUpgradeShouldPressPokemon',
                      'gStatCaught')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix15 (missing: $Marker). No files written."
  }
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix14')) {
  throw 'Sketch .ino is not fix14 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix14' 'pgp-adv7-s430-fix15'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix15, RAM-only dedupe).')
# Button runtime: stats/strategy hooks only, press path unchanged.
Replace-Exact 'Button' '#include "pp_button_runtime.h"' "#include `"pp_button_runtime.h`"`n#include `"pp_plusplus_upgrade.h`""
$OldPrompt = @'
  if (len >= 7 && data[0] == 0x00 && data[1] == 0x00 && data[2] == 0x00) {
    if (*refs.pairingStage == PAIR_STAGE_AUTHENTICATED) {
      ppStopPostAuthRuntimeScaffolding(refs);
      if (data[3] == 0x1b) {
        ppBeginRuntimeButtonEngine(refs, firstIdleDelayMs, "authenticated Pokestop/effect write");
        *refs.runtimeButtonActionArmed = false;
        *refs.runtimeButtonIdleCount = idleCountBeforeAction;
        ppEmitRuntimeButtonPreState(refs, *refs.runtimeButtonFamilyIndex, prestateSendCount, prestateSendGapMs, ackTimeoutMs);
        Serial.println("Authenticated Pokestop/effect write -> immediate runtime pre-state");
      } else if (data[3] == 0x0f) {
        ppBeginRuntimeButtonEngine(refs, firstIdleDelayMs, "authenticated prompt/effect write");
        *refs.runtimeButtonActionArmed = false;
        *refs.runtimeButtonIdleCount = idleCountBeforeAction;
        ppEmitRuntimeButtonPreState(refs, *refs.runtimeButtonFamilyIndex, prestateSendCount, prestateSendGapMs, ackTimeoutMs);
        Serial.println("Authenticated prompt/effect write -> immediate runtime pre-state");
      } else if (data[3] == 0x01 &&
                 len == 7 &&
                 data[4] == 0x0a &&
                 data[5] == 0x00 &&
                 data[6] == 0x00) {
        ppAcknowledgeRuntimeMainButtonAction(refs, idlePeriodMs);
      }
      return;
    }
'@.TrimEnd()
$NewPrompt = @'
  if (len >= 7 && data[0] == 0x00 && data[1] == 0x00 && data[2] == 0x00) {
    if (*refs.pairingStage == PAIR_STAGE_AUTHENTICATED) {
      ppStopPostAuthRuntimeScaffolding(refs);
      if (data[3] == 0x1b) {
        ppUpgradeRecordButtonPress(PP_UPGRADE_PROMPT_POKESTOP);
        ppBeginRuntimeButtonEngine(refs, firstIdleDelayMs, "authenticated Pokestop/effect write");
        *refs.runtimeButtonActionArmed = false;
        *refs.runtimeButtonIdleCount = idleCountBeforeAction;
        ppEmitRuntimeButtonPreState(refs, *refs.runtimeButtonFamilyIndex, prestateSendCount, prestateSendGapMs, ackTimeoutMs);
        Serial.println("Authenticated Pokestop/effect write -> immediate runtime pre-state");
      } else if (data[3] == 0x0f) {
        if (!ppUpgradeShouldPressPokemon()) {
          ppUpgradeRecordPrompt(PP_UPGRADE_PROMPT_POKEMON_REGISTERED, false);
          Serial.println("Pokemon prompt skipped by catch strategy NEW");
        } else {
          ppUpgradeRecordButtonPress(PP_UPGRADE_PROMPT_POKEMON_REGISTERED);
          ppBeginRuntimeButtonEngine(refs, firstIdleDelayMs, "authenticated prompt/effect write");
          *refs.runtimeButtonActionArmed = false;
          *refs.runtimeButtonIdleCount = idleCountBeforeAction;
          ppEmitRuntimeButtonPreState(refs, *refs.runtimeButtonFamilyIndex, prestateSendCount, prestateSendGapMs, ackTimeoutMs);
          Serial.println("Authenticated prompt/effect write -> immediate runtime pre-state");
        }
      } else if (data[3] == 0x01 &&
                 len == 7 &&
                 data[4] == 0x0a &&
                 data[5] == 0x00 &&
                 data[6] == 0x00) {
        ppAcknowledgeRuntimeMainButtonAction(refs, idlePeriodMs);
      }
      return;
    }
'@.TrimEnd()
Replace-Exact 'Button' $OldPrompt $NewPrompt
Replace-Exact 'Button' "  *refs.runtimeButtonIdleCount = 0;`n`n  if (*refs.runtimeButtonCurrentFamily <= 1) {" "  *refs.runtimeButtonIdleCount = 0;`n  ppUpgradeRecordAck(false);`n`n  if (*refs.runtimeButtonCurrentFamily <= 1) {"
Replace-Exact 'Button' '    Serial.println("Runtime button ack timeout -> 00 00");' "    ppUpgradeRecordAck(true);`n    Serial.println(`"Runtime button ack timeout -> 00 00`");"
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix15')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','Button','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix15 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix15. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix15, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'STATUS must show web=off sleepActualTargetMin=430 strategy=ALL caught=0.'
Write-Host 'Web test: game disconnected, Serial WEB ON (expect Web adv: advertising name+web UUID),'
Write-Host 'within 120 s open web page v7 in Bluefy/Chrome, connect, check stats/status, disconnect.'
Write-Host 'After web disconnect game advertising auto-restores; reconnect Pokemon GO.'
