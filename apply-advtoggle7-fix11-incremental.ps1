# Incremental fix10 -> fix11 baseline diagnostic (tag pgp-adv6-diag-fix11).
# fix10 on-device: fresh pair init once connected, normal disconnect /
# reconnect still asks to initialize. Log clue: 'Persist pair state
# open failed via markAuthComplete' and 'Sleep generation policy save
# skipped: InternalFS unavailable'. If pair state cannot persist, the
# app rightly asks to initialize on every reconnect -- this may be the
# root cause, and advtoggle6 would fail the same way on a full or
# corrupted InternalFS (advtoggle7 stats/settings/dedupe files).
# fix11 therefore does two things:
#  1. InternalFS diagnose/repair at boot, before the boot sequence:
#     list root files + used bytes, remove advtoggle7 upgrade files
#     (/upgrade_settings.bin, /upgrade_stats.bin, /sleep_dedupe.bin,
#     /upgrade_events.bin, /upgrade_log.bin), then write/read/remove a
#     52-byte probe file (pair-state size). Only if listing or probe
#     fails does it format InternalFS and probe again. WARNING: format
#     erases pair state, advertising toggle, and sleep policy, so a
#     fresh pair is required afterwards. pp_device_material.h is
#     compile-time and is NOT affected.
#  2. Exact advtoggle6 behavior: sleep back to original 6h33 donor
#     encoding (496-minute window), advertising timeout back to 60 s,
#     5-second Serial status restored, all ppUpgrade hooks removed,
#     upgrade files deleted from the sketch (backed up .bak-fix11),
#     identity slot include removed (slot 1 material direct).
# Goal: verify the advtoggle6 baseline reconnects again on a healthy
# InternalFS. If fix11 reconnects, re-add sleep430 etc. one at a time.
# If fix11 still asks to initialize, check the FIX11 FS boot lines and
# whether 'Persist pair state via markAuthComplete bytes=52 -> ok'
# appears; that separates FS persistence from phone/app state.
# Exact-match / unique-context only; backs up .bak-fix11; never reads
# or writes pp_device_material.h. No files written on any mismatch.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  Lifecycle = Join-Path $SketchDir 'pp_app_lifecycle.cpp'
  SleepPolicy = Join-Path $SketchDir 'pp_sleep_policy.cpp'
  SleepExport = Join-Path $SketchDir 'pp_sleep_export.cpp'
  Protocol = Join-Path $SketchDir 'pp_protocol_data.h'
  DeviceMaterial = Join-Path $SketchDir 'pp_device_material.cpp'
}
$DeleteFiles = @(
  'pp_plusplus_upgrade.cpp',
  'pp_plusplus_upgrade.h',
  'pp_identity_profile.h',
  'pp_device_material_slot2.template.h',
  '.advtoggle7-manifest.txt'
)
foreach ($f in $Files.Values) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix11')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix11')"
  }
}
foreach ($Name in $DeleteFiles) {
  $p = Join-Path $SketchDir $Name
  if ((Test-Path -LiteralPath $p) -and (Test-Path -LiteralPath ($p + '.bak-fix11'))) {
    throw "Backup already exists; refusing to overwrite: $($p + '.bak-fix11')"
  }
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix10')) {
  throw 'Sketch .ino is not fix10 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
function Replace-Pattern {
  param([string]$Key,[string]$Pattern,[string]$New)
  $Count = ([regex]::Matches($script:Contents[$Key],$Pattern)).Count
  if ($Count -ne 1) { throw "$Key expected 1 pattern match, found $Count. No files written. Pattern: $Pattern" }
  $script:Contents[$Key] = [regex]::Replace($script:Contents[$Key],$Pattern,$New.Replace('$','$$'))
}
function Remove-LinesMatching {
  param([string]$Key,[string]$Pattern,[int]$Min,[int]$Max)
  $Lines = $script:Contents[$Key] -split "`n"
  $Kept = @(); $Removed = 0
  foreach ($Line in $Lines) {
    if ($Line -match $Pattern) { $Removed++ } else { $Kept += $Line }
  }
  if ($Removed -lt $Min -or $Removed -gt $Max) {
    throw "$Key line removal count $Removed outside $Min..$Max. No files written. Pattern: $Pattern"
  }
  $script:Contents[$Key] = $Kept -join "`n"
}

# ---------- .ino: tag, InternalFS repair, advtoggle6 behavior ----------
Replace-Exact 'Ino' 'pgp-adv7-s430-fix10' 'pgp-adv6-diag-fix11'
$FsRepair = @'
#include "pp_types.h"
#include <Adafruit_LittleFS.h>
#include <InternalFileSystem.h>

// fix11 InternalFS diagnose/repair. Runs once at boot, before the
// original boot sequence loads pair state. Lists root files, removes
// advtoggle7 upgrade files, probes with a 52-byte file (pair-state
// size), and formats ONLY if listing/probe fails. Format erases pair
// state, advertising toggle, and sleep policy (fresh pair required);
// pp_device_material.h is compile-time and unaffected.
static bool fix11FsProbe()
{
  const char* path = "/fix11_probe.bin";
  InternalFS.remove(path);
  Adafruit_LittleFS_Namespace::File file(InternalFS);
  if (!file.open(path, FILE_O_WRITE)) return false;
  uint8_t buffer[52];
  for (size_t i = 0; i < sizeof(buffer); ++i) buffer[i] = 0xA5;
  const size_t written = file.write(buffer, sizeof(buffer));
  file.close();
  if (written != sizeof(buffer)) return false;
  if (!file.open(path, FILE_O_READ)) return false;
  const uint32_t size = file.size();
  file.close();
  InternalFS.remove(path);
  return size == sizeof(buffer);
}

static bool fix11FsList()
{
  Adafruit_LittleFS_Namespace::File root(InternalFS);
  if (!root.open("/")) return false;
  uint32_t used = 0;
  uint32_t count = 0;
  Adafruit_LittleFS_Namespace::File entry = root.openNextFile();
  while (entry) {
    Serial.print("FIX11 FS file: ");
    Serial.print(entry.name());
    Serial.print(" size=");
    Serial.println(entry.size());
    used += entry.size();
    count++;
    entry.close();
    entry = root.openNextFile();
  }
  root.close();
  Serial.print("FIX11 FS files=");
  Serial.print(count);
  Serial.print(" usedBytes=");
  Serial.println(used);
  return true;
}

static void fix11RepairInternalFs()
{
  Serial.println("FIX11 FS: begin");
  bool ok = InternalFS.begin();
  Serial.print("FIX11 FS: begin ok=");
  Serial.println(ok ? "yes" : "no");
  if (ok) ok = fix11FsList();
  if (ok) {
    const char* upgradeFiles[] = {"/upgrade_settings.bin",
                                  "/upgrade_stats.bin",
                                  "/sleep_dedupe.bin",
                                  "/upgrade_events.bin",
                                  "/upgrade_log.bin"};
    for (size_t i = 0; i < sizeof(upgradeFiles) / sizeof(upgradeFiles[0]);
         ++i) {
      if (InternalFS.remove(upgradeFiles[i])) {
        Serial.print("FIX11 FS: removed ");
        Serial.println(upgradeFiles[i]);
      }
    }
    ok = fix11FsProbe();
    Serial.print("FIX11 FS: probe ok=");
    Serial.println(ok ? "yes" : "no");
  }
  if (!ok) {
    Serial.println("FIX11 FS: WARNING formatting InternalFS; pair state, adv toggle and sleep policy will be erased, fresh pair required");
    const bool formatted = InternalFS.format();
    Serial.print("FIX11 FS: format ok=");
    Serial.println(formatted ? "yes" : "no");
    Serial.print("FIX11 FS: begin after format ok=");
    Serial.println(InternalFS.begin() ? "yes" : "no");
    fix11FsList();
    Serial.print("FIX11 FS: probe after format ok=");
    Serial.println(fix11FsProbe() ? "yes" : "no");
  }
  Serial.println("FIX11 FS: done");
}
'@.TrimEnd()
Replace-Exact 'Ino' "#include `"pp_types.h`"`n#include `"pp_plusplus_upgrade.h`"" $FsRepair
Replace-Exact 'Ino' 'static constexpr uint32_t ADVERTISING_NO_CONNECT_TIMEOUT_MS = 120UL * 1000UL;' 'static constexpr uint32_t ADVERTISING_NO_CONNECT_TIMEOUT_MS = 60UL * 1000UL;'
Replace-Exact 'Ino' 'static uint32_t advertisingTimeoutAt = 0;' "static uint32_t advertisingTimeoutAt = 0;`nstatic uint32_t advertisingStatusPrintAt = 0;"
Replace-Exact 'Ino' 'Serial.println("Bluetooth advertising ON for 120 seconds");' 'Serial.println("Bluetooth advertising ON for 60 seconds");'
Replace-Exact 'Ino' 'Serial.println("Bluetooth advertising OFF after 120 seconds without connection");' 'Serial.println("Bluetooth advertising OFF after 60 seconds without connection");'
$NewStatusBlock = @'
static void processAdvertisingTimeout()
{
  // Periodic status printing removed; use Serial STATUS or Web Bluetooth.
  static bool autoConnLedDisabled = false;
  if (!autoConnLedDisabled) {
    autoConnLedDisabled = true;
    Bluefruit.autoConnLed(false);
  }
'@.TrimEnd()
$OldStatusBlock = @'
static void processAdvertisingTimeout()
{
  if (advertisingToggleInitialized &&
      static_cast<int32_t>(millis() - advertisingStatusPrintAt) >= 0) {
    advertisingStatusPrintAt = millis() + 5000;
    Bluefruit.autoConnLed(false);
#ifdef LED_RED
    pinMode(LED_RED, OUTPUT);
    digitalWrite(LED_RED, HIGH);
#endif
#ifdef LED_GREEN
    pinMode(LED_GREEN, OUTPUT);
    digitalWrite(LED_GREEN, HIGH);
#endif
    pinMode(LED_BUILTIN, OUTPUT);
    digitalWrite(LED_BUILTIN, (advertisingEnabled && activeConnHandle == BLE_CONN_HANDLE_INVALID) ? LOW : HIGH);
    Serial.print("Advertising status: ");
    Serial.print(advertisingEnabled ? "ON" : "OFF");
    Serial.print(" reset_reason=0x");
    Serial.print(bootResetReason, HEX);
    Serial.print(" connected=");
    Serial.println(activeConnHandle != BLE_CONN_HANDLE_INVALID ? "yes" : "no");
  }

'@.TrimEnd()
Replace-Exact 'Ino' $NewStatusBlock $OldStatusBlock
$NewStartAdvertising = @'
static void start_advertising()
{
  ppUpgradeBootStage("start advertising: initialize toggle");
  initializeAdvertisingToggle();
  ppUpgradeBootStage(advertisingEnabled ? "start advertising: toggle ON" : "start advertising: toggle OFF (staying non-scannable)");
  if (advertisingEnabled && ppUpgradeLowBattery()) {
    advertisingEnabled = false;
    saveAdvertisingToggleState();
    Serial.println("Bluetooth advertising blocked by low battery");
  }
  ppUpgradeBootStage("start advertising: before adv branch");
  if (!advertisingEnabled) {
'@.TrimEnd()
$OldStartAdvertising = @'
static void start_advertising()
{
  initializeAdvertisingToggle();
  if (!advertisingEnabled) {
'@.TrimEnd()
Replace-Exact 'Ino' $NewStartAdvertising $OldStartAdvertising
# Remove upgrade callbacks block (any variant) up to setup_services.
Replace-Pattern 'Ino' '(?s)static bool upgradeAdvertisingEnabled\(\).*?(?=static void setup_services\(\))' ''
# Standalone ppUpgrade hook lines anywhere else in the .ino.
Remove-LinesMatching 'Ino' 'ppUpgrade(BootStage|SetupServices|ApplyConnectionPreferences|Begin|Loop|RecordAdvertising)\(' 4 20
Replace-Exact 'Ino' '  ppRunBootSequence(makeAppBootRefs());' "  fix11RepairInternalFs();`n  ppRunBootSequence(makeAppBootRefs());"

# ---------- Lifecycle: remove upgrade hooks ----------
Remove-LinesMatching 'Lifecycle' '#include "pp_plusplus_upgrade\.h"|ppUpgrade(BootStage|ReloadPersistent|RecordPairingReset|OnConnect)\(' 4 12

# ---------- Sleep policy: original function, no dedupe wrapper ----------
Remove-LinesMatching 'SleepPolicy' '#include "pp_plusplus_upgrade\.h"' 1 1
Replace-Exact 'SleepPolicy' 'static bool ppSleepPolicyShouldGenerateForAnchorInternal(uint32_t anchor)' 'bool ppSleepPolicyShouldGenerateForAnchor(uint32_t anchor)'
Replace-Pattern 'SleepPolicy' '(?s)\n// Anti-duplicate mock sleep generation.*$' "`n"

# ---------- Sleep export: original 6h33 donor encoding ----------
Replace-Pattern 'SleepExport' '(?s)static void writeConfiguredSleepTransitions\(uint8_t\* out\)\s*\{.*?\n\}\n\n(?=static void prepareReconnectSleepStateForAnchor)' ''
Replace-Pattern 'SleepExport' '(?s)  Serial\.print\("Mock sleep targetActualMin="\);.*?  Serial\.println\(gMockSleepState\.runtimeAnchor, HEX\);' "  Serial.print(`"Mock sleep session end anchor 0x`");`n  Serial.println(gMockSleepState.runtimeAnchor, HEX);"
Replace-Exact 'SleepExport' "  const uint32_t sessionStart =`n    gMockSleepState.runtimeAnchor -`n    (static_cast<uint32_t>(533) * 60U);" "  const uint32_t sessionStart =`n    gMockSleepState.runtimeAnchor - (static_cast<uint32_t>(kDonorSleepLogEndMinute) * 60U);"
Replace-Exact 'SleepExport' "  writeConfiguredSleepTransitions(`n      out + kWainaDataCommandLen + kWainaSleepLogRecordHeaderLen);" "  memcpy(out + kWainaDataCommandLen + kWainaSleepLogRecordHeaderLen,`n         kDonorSleepLogTransitions,`n         sizeof(kDonorSleepLogTransitions));"

# ---------- Identity slot include back to direct slot 1 ----------
$NewProtocolInclude = @'
#include "pp_identity_profile.h"
#if PP_IDENTITY_SLOT == 1
#if __has_include("pp_device_material.h")
#include "pp_device_material.h"
#else
#error "Missing pp_device_material.h. Generate it with tools/flash_image_reader or copy pp_device_material.template.h and fill in your own device material."
#endif
#elif PP_IDENTITY_SLOT == 2
#include "pp_device_material_slot2.h"
#elif PP_IDENTITY_SLOT == 3
#include "pp_device_material_slot3.h"
#elif PP_IDENTITY_SLOT == 4
#include "pp_device_material_slot4.h"
#else
#error "PP_IDENTITY_SLOT must be 1, 2, 3, or 4."
#endif
'@.TrimEnd()
$OldProtocolInclude = @'
#if __has_include("pp_device_material.h")
#include "pp_device_material.h"
#else
#error "Missing pp_device_material.h. Generate it with tools/flash_image_reader or copy pp_device_material.template.h and fill in your own device material."
#endif
'@.TrimEnd()
Replace-Exact 'Protocol' $NewProtocolInclude $OldProtocolInclude
Replace-Exact 'DeviceMaterial' "#include `"pp_identity_profile.h`"`n#if PP_IDENTITY_SLOT == 1`n#include `"pp_device_material.h`"`n#elif PP_IDENTITY_SLOT == 2`n#include `"pp_device_material_slot2.h`"`n#elif PP_IDENTITY_SLOT == 3`n#include `"pp_device_material_slot3.h`"`n#elif PP_IDENTITY_SLOT == 4`n#include `"pp_device_material_slot4.h`"`n#else`n#error `"PP_IDENTITY_SLOT must be 1, 2, 3, or 4.`"`n#endif" '#include "pp_device_material.h"'

# ---------- Validate: no upgrade references remain ----------
foreach ($Key in $Files.Keys) {
  if ($script:Contents[$Key] -match 'ppUpgrade|pp_plusplus_upgrade|pp_identity_profile|PP_IDENTITY_SLOT|writeConfiguredSleepTransitions') {
    throw "$Key still references upgrade module after fix11 transform. No files written."
  }
}
if (-not $script:Contents['Ino'].Contains('pgp-adv6-diag-fix11')) {
  throw 'Build tag validation failed. No files written.'
}
foreach ($f in $Files.Values) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix11')
}
foreach ($Name in $DeleteFiles) {
  $p = Join-Path $SketchDir $Name
  if (Test-Path -LiteralPath $p) {
    Copy-Item -LiteralPath $p -Destination ($p + '.bak-fix11')
  }
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in $Files.Keys) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
foreach ($Name in $DeleteFiles) {
  $p = Join-Path $SketchDir $Name
  if (Test-Path -LiteralPath $p) {
    Remove-Item -LiteralPath $p -Force
    Write-Host "Removed upgrade file (backup .bak-fix11): $Name"
  }
}
Write-Host 'pgp-adv6-diag-fix11 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix11. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv6-diag-fix11, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Boot Serial must show FIX11 FS lines; format only happens if list/probe fails.'
Write-Host 'Test: fresh pair, normal disconnect, reconnect must NOT ask to initialize.'
Write-Host 'Log must show Persist pair state via markAuthComplete bytes=52 -> ok (not open failed).'
