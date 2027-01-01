# Incremental fix9 -> fix10 (short tag pgp-adv7-s430-fix10).
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only (unique context; duplicate snippets in the real
# sketch are handled by including surrounding lines); backs up
# .bak-fix10; never touches pp_device_material.h.
# fix9 on-device: fresh pair needs initialize twice, normal
# disconnect/reconnect still stalls after auth25 and asks to
# initialize. Ruled out: web GATT, connection preferences, periodic
# work, uuid128 count, advertising interval, restartOnDisconnect,
# Serial/watchdog in loop, battery ADC, boot prints, callback
# stats, button classify. fix10 is the strongest diagnostic:
# advtoggle6 exact game path + sleep430 encoding + 120 s adv +
# minimal STATUS/ADV, upgrade module reduced to an inert stub.
#  - pp_plusplus_upgrade.cpp replaced by a minimal stub: no BLE
#    service objects, no stats/event/settings storage, no web,
#    no watchdog, no battery ADC (removes code/RAM difference)
#  - pp_button_runtime.cpp restored to exact advtoggle6 inline
#    prompt handling (DeferredButton refactor removed)
#  - pp_app_lifecycle.cpp disconnect tail restored to exact
#    advtoggle6 tail (web-session branch removed)
#  - sleep430 hard-coded 430/533 in pp_sleep_export.cpp (no
#    settings file or accessor calls in the sleep path)
#  - sleep dedupe RAM-only in the reconnect path: loaded once and
#    saved only on disconnected loop ticks, no InternalFS IO in
#    any BLE callback or sleep-policy call
# Kept: sleep430/dedupe, 120 s adv, adv OFF non-scannable, Serial
# STATUS/ADV ON/OFF while disconnected, LED off while connected.
# Disabled in fix10: Web Bluetooth, catch strategy/delay,
# stats/log, battery voltage, watchdog, configurable sleep.
# If fix10 reconnects, features return one at a time. If it still
# stalls after auth25, remaining differences are the sleep430
# encoding itself, 120 s adv, .ino hook call sites (no-ops), and
# the compile-time identity slot include.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  Lifecycle = Join-Path $SketchDir 'pp_app_lifecycle.cpp'
  Button = Join-Path $SketchDir 'pp_button_runtime.cpp'
  SleepPolicy = Join-Path $SketchDir 'pp_sleep_policy.cpp'
  SleepExport = Join-Path $SketchDir 'pp_sleep_export.cpp'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
  UpgradeH = Join-Path $SketchDir 'pp_plusplus_upgrade.h'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
$SrcH = Join-Path $SrcDir 'pp_plusplus_upgrade.h'
foreach ($f in @($Files.Values) + @($SrcCpp,$SrcH)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix10')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix10')"
  }
}
# Validate the sketch really is fix9 before overwriting anything.
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix9 bisect: completely inert during a game connection',
                      'fix9 bisect: exact advtoggle6 prompt mapping only',
                      'fix9 bisect: watchdog not started')) {
  if (-not $SketchCpp.Contains($Marker)) {
    throw "Sketch pp_plusplus_upgrade.cpp is not fix9 (missing: $Marker). No files written."
  }
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix10 diagnostic build: advtoggle6 exact game path',
                      'RAM only; no file IO in the sleep-policy')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix10 (missing: $Marker). No files written."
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
Replace-Exact 'Ino' 'pgp-adv7-s430-fix9' 'pgp-adv7-s430-fix10'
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
Replace-Exact 'Lifecycle' $NewDisconnectTail $OldDisconnectTail

# Button runtime: exact advtoggle6 inline prompt handling.
Replace-Exact 'Button' "#include `"pp_button_runtime.h`"`n#include `"pp_plusplus_upgrade.h`"" '#include "pp_button_runtime.h"'
$DeferredButton = @'
namespace {

struct DeferredButton {
  bool active;
  PpUpgradePromptKind kind;
  ButtonRuntimeRefs refs;
  uint8_t idleCountBeforeAction;
  uint8_t prestateSendCount;
  uint32_t prestateSendGapMs;
  uint32_t ackTimeoutMs;
  uint32_t firstIdleDelayMs;
  uint32_t at;
};

static DeferredButton gDeferredButton = {};

static void reactToPromptNow(const ButtonRuntimeRefs& refs,
                             PpUpgradePromptKind kind,
                             uint8_t idleCountBeforeAction,
                             uint8_t prestateSendCount,
                             uint32_t prestateSendGapMs,
                             uint32_t ackTimeoutMs,
                             uint32_t firstIdleDelayMs)
{
  ppBeginRuntimeButtonEngine(
      refs, firstIdleDelayMs,
      kind == PP_UPGRADE_PROMPT_POKESTOP ? "authenticated Pokestop/effect write"
                                         : "authenticated prompt/effect write");
  *refs.runtimeButtonActionArmed = false;
  *refs.runtimeButtonIdleCount = idleCountBeforeAction;
  ppUpgradeRecordButtonPress(kind);
  ppEmitRuntimeButtonPreState(refs, *refs.runtimeButtonFamilyIndex,
                             prestateSendCount, prestateSendGapMs, ackTimeoutMs);
}

}  // namespace

void ppNotifyButtonState(const ButtonRuntimeRefs& refs)
'@.TrimEnd()
Replace-Exact 'Button' $DeferredButton 'void ppNotifyButtonState(const ButtonRuntimeRefs& refs)'
Replace-Exact 'Button' "void ppResetRuntimeButtonEngine(const ButtonRuntimeRefs& refs)`n{`n  gDeferredButton.active = false;" "void ppResetRuntimeButtonEngine(const ButtonRuntimeRefs& refs)`n{"
Replace-Exact 'Button' "  *refs.runtimeButtonIdleCount = 0;`n  ppUpgradeRecordAck(false);`n`n  if (*refs.runtimeButtonCurrentFamily <= 1) {" "  *refs.runtimeButtonIdleCount = 0;`n`n  if (*refs.runtimeButtonCurrentFamily <= 1) {"
Replace-Exact 'Button' "    ppUpgradeRecordAck(true);`n    Serial.println(`"Runtime button ack timeout -> 00 00`");" '    Serial.println("Runtime button ack timeout -> 00 00");'
$NewProcessStart = @'
void ppProcessRuntimeButtonEngineIfNeeded(const ButtonRuntimeRefs& refs,
                                          uint8_t idleCountBeforeAction,
                                          uint32_t idlePeriodMs)
{
  if (gDeferredButton.active &&
      static_cast<int32_t>(millis() - gDeferredButton.at) >= 0) {
    DeferredButton deferred = gDeferredButton;
    gDeferredButton.active = false;
    if (*refs.pairingStage == PAIR_STAGE_AUTHENTICATED) {
      reactToPromptNow(deferred.refs, deferred.kind,
                       deferred.idleCountBeforeAction,
                       deferred.prestateSendCount,
                       deferred.prestateSendGapMs,
                       deferred.ackTimeoutMs,
                       deferred.firstIdleDelayMs);
    }
  }
  if (!*refs.runtimeButtonEngineActive || *refs.pairingStage != PAIR_STAGE_AUTHENTICATED) {
'@.TrimEnd()
$OldProcessStart = @'
void ppProcessRuntimeButtonEngineIfNeeded(const ButtonRuntimeRefs& refs,
                                          uint8_t idleCountBeforeAction,
                                          uint32_t idlePeriodMs)
{
  if (!*refs.runtimeButtonEngineActive || *refs.pairingStage != PAIR_STAGE_AUTHENTICATED) {
'@.TrimEnd()
Replace-Exact 'Button' $NewProcessStart $OldProcessStart
$NewMaybeTrigger = @'
  if (len >= 7 && data[0] == 0x00 && data[1] == 0x00 && data[2] == 0x00) {
    if (*refs.pairingStage == PAIR_STAGE_AUTHENTICATED) {
      ppStopPostAuthRuntimeScaffolding(refs);
      const PpUpgradePromptKind kind = ppUpgradeClassifyLedPayload(data, len);
      if (kind == PP_UPGRADE_PROMPT_ACK) {
        ppAcknowledgeRuntimeMainButtonAction(refs, idlePeriodMs);
      } else if (kind == PP_UPGRADE_PROMPT_POKEMON_NEW ||
                 kind == PP_UPGRADE_PROMPT_POKEMON_REGISTERED ||
                 kind == PP_UPGRADE_PROMPT_POKESTOP) {
        const PpUpgradeSettings& settings = ppUpgradeSettings();
        bool willPress = true;
        if (kind == PP_UPGRADE_PROMPT_POKEMON_NEW && !settings.catchNew) willPress = false;
        if (kind == PP_UPGRADE_PROMPT_POKEMON_REGISTERED && !settings.catchRegistered) willPress = false;
        // Separate auto-catch/auto-spin switches are a future feature;
        // PokeStop prompts therefore keep the current always-press behavior.
        ppUpgradeRecordPrompt(kind, willPress);
        if (!willPress) {
          Serial.println("Prompt skipped by catch strategy settings");
        } else {
          const uint32_t delayMs = ppUpgradePressDelayMs();
          if (delayMs == 0) {
            reactToPromptNow(refs, kind, idleCountBeforeAction,
                             prestateSendCount, prestateSendGapMs,
                             ackTimeoutMs, firstIdleDelayMs);
          } else {
            gDeferredButton.active = true;
            gDeferredButton.kind = kind;
            gDeferredButton.refs = refs;
            gDeferredButton.idleCountBeforeAction = idleCountBeforeAction;
            gDeferredButton.prestateSendCount = prestateSendCount;
            gDeferredButton.prestateSendGapMs = prestateSendGapMs;
            gDeferredButton.ackTimeoutMs = ackTimeoutMs;
            gDeferredButton.firstIdleDelayMs = firstIdleDelayMs;
            gDeferredButton.at = millis() + delayMs;
            Serial.print("Prompt press delayed ms=");
            Serial.println(delayMs);
          }
        }
      }
      return;
    }
'@.TrimEnd()
$OldMaybeTrigger = @'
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
Replace-Exact 'Button' $NewMaybeTrigger $OldMaybeTrigger

# Sleep policy wrapper stays, but dedupe is RAM-only in fix10 and the
# generation Serial print is removed from the sleep path. The wrapper
# comment in the real sketch predates the fix9 tag (no tag / older tag
# wording), so match that one comment line by pattern, not exact text.
if (-not $script:Contents['SleepPolicy'].Contains('ppUpgradeSleepSessionAlreadyGenerated')) {
  throw 'SleepPolicy dedupe wrapper not found. No files written.'
}
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix10, RAM-only dedupe).')
$GenPrint = "    ppUpgradeRecordSleepSessionGenerated(sessionEnd);`n    Serial.print(`"Mock sleep session generation recorded; session end anchor 0x`");`n    Serial.println(sessionEnd, HEX);"
if ($script:Contents['SleepPolicy'].Contains($GenPrint)) {
  Replace-Exact 'SleepPolicy' $GenPrint '    ppUpgradeRecordSleepSessionGenerated(sessionEnd);'
} elseif (-not $script:Contents['SleepPolicy'].Contains('ppUpgradeRecordSleepSessionGenerated(sessionEnd);')) {
  throw 'SleepPolicy generation record call not found. No files written.'
}
# Sleep430 hard-coded constants; no upgrade accessor calls.
Replace-Exact 'SleepExport' "#include `"pp_sleep_export.h`"`n#include `"pp_plusplus_upgrade.h`"" '#include "pp_sleep_export.h"'
Replace-Exact 'SleepExport' '  const uint16_t targetActual = ppUpgradeSleepActualDurationMinutes();' '  const uint16_t targetActual = 430;  // fix10: fixed 7h10 actual sleep'
Replace-Exact 'SleepExport' '  const uint16_t targetWindow = ppUpgradeSleepWindowMinutes();' '  const uint16_t targetWindow = 533;  // fix10: 430 + 103 awake difference'
Replace-Exact 'SleepExport' '  Serial.print(ppUpgradeSleepActualDurationMinutes());' '  Serial.print(430);'
Replace-Exact 'SleepExport' '  Serial.print(ppUpgradeSleepWindowMinutes());' '  Serial.print(533);'
Replace-Exact 'SleepExport' "    gMockSleepState.runtimeAnchor -`n    (static_cast<uint32_t>(ppUpgradeSleepWindowMinutes()) * 60U);" "    gMockSleepState.runtimeAnchor -`n    (static_cast<uint32_t>(533) * 60U);"
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix10')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','Lifecycle','Button','SleepPolicy','SleepExport')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix10 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix10. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix10, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: send STATUS while disconnected; web=off, battery_mV=0, sleepActualTargetMin=430.'
Write-Host 'Test: fresh pair if prompted, normal disconnect, reconnect must NOT ask to initialize.'
