$ErrorActionPreference = 'Stop'

# Pure ASCII for Windows PowerShell 5.1. This script never reads or writes
# pp_device_material.h. It validates every exact replacement before writing.
$ChineseFolder = -join ([char[]](0x539F, 0x59CB, 0x6A94, 0x6848))
$Root = Join-Path 'C:\Users\Dennis\Downloads\XA' $ChineseFolder
$Root = Join-Path $Root 'OK\pgpemu_nrf52_plusplus_exp'
$SourceDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$BackupSuffix = '.bak-advtoggle7'
$ManifestPath = Join-Path $Root '.advtoggle7-manifest.txt'

if (-not (Test-Path -LiteralPath $Root)) { throw "Sketch folder not found: $Root" }
if (-not (Test-Path -LiteralPath $SourceDir)) {
    throw "Source folder not found: $SourceDir. Copy the whole upgrade-advtoggle7 folder beside this script."
}
if (Test-Path -LiteralPath $ManifestPath) {
    throw "Manifest already exists; upgrade may already be applied: $ManifestPath"
}

$ModifiedFiles = @(
    'pgpemu_nrf52_plusplus_exp.ino',
    'pp_app_lifecycle.cpp',
    'pp_ble_refs.h',
    'pp_sleep_policy.cpp',
    'pp_sleep_export.cpp',
    'pp_sleep_export.h',
    'pp_protocol_data.h',
    'pp_device_material.cpp'
)
$NewFiles = @(
    'pp_plusplus_upgrade.h',
    'pp_plusplus_upgrade.cpp',
    'pp_identity_profile.h',
    'pp_device_material_slot2.template.h'
)

$Contents = @{}
foreach ($Name in $ModifiedFiles) {
    $Path = Join-Path $Root $Name
    if (-not (Test-Path -LiteralPath $Path)) { throw "File not found: $Path" }
    if (Test-Path -LiteralPath ($Path + $BackupSuffix)) {
        throw "Backup already exists; refusing to overwrite rollback data: $($Path + $BackupSuffix)"
    }
    $Contents[$Name] = [System.IO.File]::ReadAllText($Path).Replace("`r`n", "`n")
}
foreach ($Name in $NewFiles) {
    $Source = Join-Path $SourceDir $Name
    $Dest = Join-Path $Root $Name
    if (-not (Test-Path -LiteralPath $Source)) { throw "Package source missing: $Source" }
    if (Test-Path -LiteralPath $Dest) {
        $Existing = [System.IO.File]::ReadAllText($Dest).Replace("`r`n", "`n")
        $Packaged = [System.IO.File]::ReadAllText($Source).Replace("`r`n", "`n")
        if ($Existing -ne $Packaged) {
            throw "New file already exists with different content; refusing to overwrite: $Dest"
        }
    }
}

function Replace-Exact {
    param([string]$FileName, [string]$OldText, [string]$NewText)
    $OldText = $OldText.Replace("`r`n", "`n")
    $NewText = $NewText.Replace("`r`n", "`n")
    $Count = ([regex]::Matches($script:Contents[$FileName], [regex]::Escape($OldText))).Count
    if ($Count -ne 1) {
        throw "$FileName expected 1 exact match but found $Count. No files have been written. Pattern: $OldText"
    }
    $script:Contents[$FileName] = $script:Contents[$FileName].Replace($OldText, $NewText)
}

# ---------- .ino: build tag, timeout, remove 5 s status, callbacks ----------
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle6-nored-sleepnight' `
    'pgp-adv7-s430-fix10'
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    '#include "pp_types.h"' `
    "#include `"pp_types.h`"`n#include `"pp_plusplus_upgrade.h`""
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    'static constexpr uint32_t ADVERTISING_NO_CONNECT_TIMEOUT_MS = 60UL * 1000UL;' `
    'static constexpr uint32_t ADVERTISING_NO_CONNECT_TIMEOUT_MS = 120UL * 1000UL;'
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    "static uint32_t advertisingTimeoutAt = 0;`nstatic uint32_t advertisingStatusPrintAt = 0;" `
    'static uint32_t advertisingTimeoutAt = 0;'
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    'Serial.println("Bluetooth advertising ON for 60 seconds");' `
    'Serial.println("Bluetooth advertising ON for 120 seconds");'
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    'Serial.println("Bluetooth advertising OFF after 60 seconds without connection");' `
    'Serial.println("Bluetooth advertising OFF after 120 seconds without connection");'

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
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' $OldStatusBlock $NewStatusBlock

Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    "  advertisingEnabled = false;`n  advertisingTimeoutArmed = false;`n  saveAdvertisingToggleState();" `
    "  advertisingEnabled = false;`n  advertisingTimeoutArmed = false;`n  saveAdvertisingToggleState();`n  ppUpgradeRecordAdvertising(false);"

$OldStartAdvertising = @'
static void start_advertising()
{
  initializeAdvertisingToggle();
  if (!advertisingEnabled) {
'@.TrimEnd()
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
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' $OldStartAdvertising $NewStartAdvertising

# fix8/fix9: ppUpgradeApplyConnectionPreferences() is a no-op; original GAP
# preferences stand exactly as in advtoggle6 (see upgrade cpp).
# fix4: stage logs around the next calls after setup_services returns.
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    '  ppStartAdvertising(makeBleAdvertisingConfig());' `
    "  ppUpgradeBootStage(`"start advertising: before ppStartAdvertising`");`n  ppStartAdvertising(makeBleAdvertisingConfig());`n  ppUpgradeBootStage(`"start advertising: ppStartAdvertising returned`");"
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    '    Serial.println("Bluetooth advertising OFF (press RES once to turn on)");' `
    "    ppUpgradeBootStage(`"start advertising: adv OFF branch, staying non-scannable`");`n    Serial.println(`"Bluetooth advertising OFF (press RES once to turn on)`");"

$UpgradeCallbacks = @'
static bool upgradeAdvertisingEnabled()
{
  return advertisingEnabled;
}

static bool upgradeConnected()
{
  return activeConnHandle != BLE_CONN_HANDLE_INVALID;
}

static uint8_t upgradePairingStage()
{
  return static_cast<uint8_t>(pairingStage);
}

static void upgradeSetAdvertising(bool enabled, const char* reason)
{
  initializeAdvertisingToggle();
  if (enabled && ppUpgradeLowBattery()) {
    Serial.println("ADV ON rejected: low battery");
    return;
  }
  advertisingEnabled = enabled;
  saveAdvertisingToggleState();
  ppUpgradeRecordAdvertising(enabled);
  Serial.print("Advertising set ");
  Serial.print(enabled ? "ON" : "OFF");
  Serial.print(" via ");
  Serial.println(reason);
  if (!enabled) {
    advertisingTimeoutArmed = false;
    Bluefruit.Advertising.stop();
  } else if (activeConnHandle == BLE_CONN_HANDLE_INVALID) {
    start_advertising();
  }
}

static void upgradeResetPairing(const char* reason)
{
  resetPairingFromApp(reason);
}

static PpUpgradeCallbacks makeUpgradeCallbacks()
{
  PpUpgradeCallbacks callbacks = {
    upgradeAdvertisingEnabled,
    upgradeConnected,
    upgradePairingStage,
    upgradeSetAdvertising,
    upgradeResetPairing,
    BUILD_TAG
  };
  return callbacks;
}

static void setup_services()
'@.TrimEnd()
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' 'static void setup_services()' $UpgradeCallbacks

Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    "  ppSetupPokemonGoPlusTopology(makeBleTopologyRefs(), makeBleSetupCallbacks());`n}" `
    "  ppUpgradeBootStage(`"setup services: before Pokemon topology`");`n  ppSetupPokemonGoPlusTopology(makeBleTopologyRefs(), makeBleSetupCallbacks());`n  ppUpgradeBootStage(`"setup services: Pokemon topology done`");`n  ppUpgradeSetupServices();`n  ppUpgradeBootStage(`"setup services: upgrade services done`");`n}"
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    "  ppConfigureGapPreferences(makeBleGapPreferenceConfig());`n}" `
    "  ppUpgradeBootStage(`"gap preferences: before`");`n  ppConfigureGapPreferences(makeBleGapPreferenceConfig());`n  ppUpgradeBootStage(`"gap preferences: applying upgrade preferences`");`n  ppUpgradeApplyConnectionPreferences();`n  ppUpgradeBootStage(`"gap preferences: done`");`n}"
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    "  bootResetReason = NRF_POWER->RESETREAS;`n  NRF_POWER->RESETREAS = bootResetReason;`n  ppRunBootSequence(makeAppBootRefs());" `
    "  bootResetReason = NRF_POWER->RESETREAS;`n  NRF_POWER->RESETREAS = bootResetReason;`n  ppUpgradeBegin(makeUpgradeCallbacks());`n  ppUpgradeBootStage(`"setup entered`");`n  ppUpgradeBootStage(`"before original boot sequence`");`n  ppRunBootSequence(makeAppBootRefs());`n  ppUpgradeBootStage(`"original boot sequence returned; entering loop`");"
Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    "  ppRunMainLoopTick(makeAppLoopRefs());`n  processAdvertisingTimeout();" `
    "  ppRunMainLoopTick(makeAppLoopRefs());`n  processAdvertisingTimeout();`n  ppUpgradeLoop();"

# ---------- Advertising interval / power profile ----------
# fix9 bisect: advertising interval stays the original
# REAL_PLUSPLUS_ADV_INTERVAL_UNITS constant. fix6-fix8 substituted
# ppUpgradeAdvertisingIntervalUnits() (power-profile dependent);
# power-profile advertising tuning is disabled until reconnect is
# proven again.

# ---------- Lifecycle: web-session isolation, stats, reload, BLE table ----------
Replace-Exact 'pp_app_lifecycle.cpp' `
    '#include "pp_sleep_export.h"' `
    "#include `"pp_sleep_export.h`"`n#include `"pp_plusplus_upgrade.h`""
Replace-Exact 'pp_app_lifecycle.cpp' `
    "  ppClearReconnectSleepPolicyState();`n  Bluefruit.Periph.clearBonds();" `
    "  ppClearReconnectSleepPolicyState();`n  Bluefruit.Periph.clearBonds();`n  ppUpgradeRecordPairingReset();"
Replace-Exact 'pp_app_lifecycle.cpp' `
    "  *refs.activeConnHandle = conn_handle;`n  *refs.connStartedAt = millis();" `
    "  *refs.activeConnHandle = conn_handle;`n  ppUpgradeOnConnect();`n  *refs.connStartedAt = millis();"

# fix10 diagnostic: disconnect tail stays the exact advtoggle6 tail
# (no web-session branch; web is disabled in fix10).
Replace-Exact 'pp_app_lifecycle.cpp' `
    'Bluefruit.configUuid128Count(40);' `
    "ppUpgradeBootStage(`"lifecycle: config UUID128 count`");`n  Bluefruit.configUuid128Count(40);"
Replace-Exact 'pp_app_lifecycle.cpp' `
    'Bluefruit.configAttrTableSize(8192);' `
    "ppUpgradeBootStage(`"lifecycle: config attr table (proven 8192)`");`n  Bluefruit.configAttrTableSize(8192);`n  ppUpgradeBootStage(`"lifecycle: BLE config done`");"
Replace-Exact 'pp_app_lifecycle.cpp' `
    "  Serial.println(*refs.persistentStoreReady ? `"true`" : `"false`");" `
    "  Serial.println(*refs.persistentStoreReady ? `"true`" : `"false`");`n  ppUpgradeBootStage(`"lifecycle: persistent store ready; reloading upgrade data`");`n  ppUpgradeReloadPersistent();`n  ppUpgradeBootStage(`"lifecycle: upgrade data reload returned`");"

# ---------- Button runtime ----------
# fix10 diagnostic: pp_button_runtime.cpp is NOT modified. The exact
# advtoggle6 inline prompt handling stands (no DeferredButton
# refactor, no classify/strategy/delay hooks).

# ---------- Sleep enable + anti-duplicate ----------
Replace-Exact 'pp_sleep_policy.cpp' `
    '#include "pp_sleep_policy.h"' `
    "#include `"pp_sleep_policy.h`"`n#include `"pp_plusplus_upgrade.h`""
# Rename the original policy decision to an internal function, then append
# a wrapper below. The wrapper records the generated session end date in
# /sleep_dedupe.bin (upgrade module), which pairing reset does not clear.
Replace-Exact 'pp_sleep_policy.cpp' `
    "bool ppSleepPolicyShouldGenerateForAnchor(uint32_t anchor)`n{`n  ppSleepPolicyLoadIfNeeded();" `
    "static bool ppSleepPolicyShouldGenerateForAnchorInternal(uint32_t anchor)`n{`n  ppSleepPolicyLoadIfNeeded();"
$SleepDedupeWrapper = @'

// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix10, RAM-only dedupe).
// repair18 / initialize / CLEAR PAIRING clear the original sleep policy,
// but they do not clear /sleep_dedupe.bin. A session whose Taipei session
// end date was already generated is suppressed here, before the original
// initialArmed / 18-hour policy can generate it again. A distinct next
// day still goes through the original policy unchanged.
bool ppSleepPolicyShouldGenerateForAnchor(uint32_t anchor)
{
  if (!ppUpgradeSleepDataEnabled()) {
    return false;
  }
  const uint32_t sessionEnd = ppUpgradeSleepSessionEndForAnchor(anchor);
  if (ppUpgradeSleepSessionAlreadyGenerated(sessionEnd)) {
    ppUpgradeRecordSleepDuplicateSuppressed(sessionEnd);
    return false;
  }
  const bool shouldGenerate =
      ppSleepPolicyShouldGenerateForAnchorInternal(anchor);
  if (shouldGenerate) {
    ppUpgradeRecordSleepSessionGenerated(sessionEnd);
  }
  return shouldGenerate;
}
'@.TrimEnd()
if ($Contents['pp_sleep_policy.cpp'].Contains('ppUpgradeSleepSessionAlreadyGenerated')) {
    throw 'Sleep dedupe wrapper already present; refusing to write.'
}
$Contents['pp_sleep_policy.cpp'] =
    $Contents['pp_sleep_policy.cpp'].TrimEnd() + "`n" + $SleepDedupeWrapper + "`n"

# ---------- Sleep duration: exact donor transition encoding ----------
# Uploaded pp_sleep_export.cpp encoding (verified 2026-12-30):
# kDonorSleepLogTransitions is 16 little-endian uint16 entries:
#   bits 0..11  = minute offset from session start
#   bits 12..15 = stage code (0, 1, or 4 in the donor record)
# Donor offsets/stages:
#   0/4, 23/1, 24/0, 64/1, 79/0, 148/1, 149/4, 155/1, 220/0,
#   313/1, 327/0, 345/1, 364/4, 373/1, 417/4, 496/4
# Credited sleep is onset offset 24 to wake offset 417 = 393 minutes.
# The 103 minutes outside that interval are 24 before onset + 79 after
# wake. For a configured actual duration A, keep those margins, scale
# only transitions inside [24,417] to [24,24+A], set wake to 24+A and
# final offset/window to A+103. Default A=430: window 533, 22:07-07:00.
$SleepExportCombined = $Contents['pp_sleep_export.h'] + "`n" + $Contents['pp_sleep_export.cpp']
if ($SleepExportCombined.Contains('writeConfiguredSleepTransitions')) {
    throw 'Sleep duration adjustment already present; refusing to write.'
}
$ExactSleepEncoding = @(
    'static constexpr uint16_t kDonorSleepLogEndMinute = 496;',
    "static constexpr uint8_t kDonorSleepLogTransitions[0x20] = {`n  0x00, 0x40, 0x17, 0x10, 0x18, 0x00, 0x40, 0x10,`n  0x4F, 0x00, 0x94, 0x10, 0x95, 0x40, 0x9B, 0x10,`n  0xDC, 0x00, 0x39, 0x11, 0x47, 0x01, 0x59, 0x11,`n  0x6C, 0x41, 0x75, 0x11, 0xA1, 0x41, 0xF0, 0x41`n};",
    "  const uint32_t sessionStart =`n    gMockSleepState.runtimeAnchor - (static_cast<uint32_t>(kDonorSleepLogEndMinute) * 60U);",
    "  memcpy(out + kWainaDataCommandLen + kWainaSleepLogRecordHeaderLen,`n         kDonorSleepLogTransitions,`n         sizeof(kDonorSleepLogTransitions));"
)
foreach ($Pattern in $ExactSleepEncoding) {
    $Count = ([regex]::Matches($Contents['pp_sleep_export.cpp'], [regex]::Escape($Pattern))).Count
    if ($Count -ne 1) {
        throw "pp_sleep_export.cpp exact sleep encoding match count $Count, expected 1. No files have been written."
    }
}
$OldSleepPrepare = @'
static void prepareReconnectSleepStateForAnchor(uint32_t anchor)
{
  clearSleepStreamStage();
  gMockSleepState = kDefaultMockSleepState;
  gMockSleepState.runtimeAnchor = sleepSessionEndForAnchorTaipei(anchor);
  Serial.print("Mock sleep session end anchor 0x");
  Serial.println(gMockSleepState.runtimeAnchor, HEX);
'@.TrimEnd()
$NewSleepPrepare = @'
static void writeConfiguredSleepTransitions(uint8_t* out)
{
  const uint16_t targetActual = 430;  // fix10: fixed 7h10 actual sleep
  const uint16_t targetWindow = 533;  // fix10: 430 + 103 awake difference
  constexpr uint16_t kDonorOnsetMinute = 24;
  constexpr uint16_t kDonorWakeMinute = 417;
  constexpr uint16_t kDonorActualMinutes = 393;
  uint16_t previousOffset = 0;
  for (size_t i = 0; i < sizeof(kDonorSleepLogTransitions); i += 2) {
    const uint16_t donorEntry =
        static_cast<uint16_t>(kDonorSleepLogTransitions[i]) |
        (static_cast<uint16_t>(kDonorSleepLogTransitions[i + 1]) << 8);
    const uint16_t donorOffset = static_cast<uint16_t>(donorEntry & 0x0fffU);
    const uint16_t stage = static_cast<uint16_t>(donorEntry >> 12);
    uint16_t offset = donorOffset;
    if (donorOffset > kDonorOnsetMinute && donorOffset < kDonorWakeMinute) {
      const uint32_t scaled =
          (static_cast<uint32_t>(donorOffset - kDonorOnsetMinute) *
               targetActual +
           (kDonorActualMinutes / 2U)) /
          kDonorActualMinutes;
      offset = static_cast<uint16_t>(kDonorOnsetMinute + scaled);
      const uint16_t wakeOffset =
          static_cast<uint16_t>(kDonorOnsetMinute + targetActual);
      if (offset <= previousOffset) {
        offset = static_cast<uint16_t>(previousOffset + 1U);
      }
      if (offset >= wakeOffset) {
        offset = static_cast<uint16_t>(wakeOffset - 1U);
      }
    } else if (donorOffset == kDonorWakeMinute) {
      offset = static_cast<uint16_t>(kDonorOnsetMinute + targetActual);
    } else if (donorOffset > kDonorWakeMinute) {
      offset = targetWindow;
    }
    const uint16_t entry =
        static_cast<uint16_t>((stage << 12) | (offset & 0x0fffU));
    out[i] = static_cast<uint8_t>(entry & 0xffU);
    out[i + 1] = static_cast<uint8_t>((entry >> 8) & 0xffU);
    previousOffset = offset;
  }
}

static void prepareReconnectSleepStateForAnchor(uint32_t anchor)
{
  clearSleepStreamStage();
  gMockSleepState = kDefaultMockSleepState;
  gMockSleepState.runtimeAnchor = sleepSessionEndForAnchorTaipei(anchor);
  Serial.print("Mock sleep targetActualMin=");
  Serial.print(430);
  Serial.print(" windowMin=");
  Serial.print(533);
  Serial.print(" session end anchor 0x");
  Serial.println(gMockSleepState.runtimeAnchor, HEX);
'@.TrimEnd()
# fix10 diagnostic: sleep430 constants are hard-coded below; the
# sleep export does not include or call the upgrade module.
Replace-Exact 'pp_sleep_export.cpp' $OldSleepPrepare $NewSleepPrepare
Replace-Exact 'pp_sleep_export.cpp' `
    "  const uint32_t sessionStart =`n    gMockSleepState.runtimeAnchor - (static_cast<uint32_t>(kDonorSleepLogEndMinute) * 60U);" `
    "  const uint32_t sessionStart =`n    gMockSleepState.runtimeAnchor -`n    (static_cast<uint32_t>(533) * 60U);"
Replace-Exact 'pp_sleep_export.cpp' `
    "  memcpy(out + kWainaDataCommandLen + kWainaSleepLogRecordHeaderLen,`n         kDonorSleepLogTransitions,`n         sizeof(kDonorSleepLogTransitions));" `
    "  writeConfiguredSleepTransitions(`n      out + kWainaDataCommandLen + kWainaSleepLogRecordHeaderLen);"

# ---------- Compile-time identity slots; slot 1 file untouched ----------
$OldProtocolInclude = @'
#if __has_include("pp_device_material.h")
#include "pp_device_material.h"
#else
#error "Missing pp_device_material.h. Generate it with tools/flash_image_reader or copy pp_device_material.template.h and fill in your own device material."
#endif
'@.TrimEnd()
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
Replace-Exact 'pp_protocol_data.h' $OldProtocolInclude $NewProtocolInclude
Replace-Exact 'pp_device_material.cpp' `
    '#include "pp_device_material.h"' `
    "#include `"pp_identity_profile.h`"`n#if PP_IDENTITY_SLOT == 1`n#include `"pp_device_material.h`"`n#elif PP_IDENTITY_SLOT == 2`n#include `"pp_device_material_slot2.h`"`n#elif PP_IDENTITY_SLOT == 3`n#include `"pp_device_material_slot3.h`"`n#elif PP_IDENTITY_SLOT == 4`n#include `"pp_device_material_slot4.h`"`n#else`n#error `"PP_IDENTITY_SLOT must be 1, 2, 3, or 4.`"`n#endif"

# ---------- Validate, back up, then write ----------
foreach ($Name in $ModifiedFiles) {
    if ($Contents[$Name].Contains('pp_device_material.h') -and $Name -eq 'pgpemu_nrf52_plusplus_exp.ino') {
        throw 'Unexpected device material reference in .ino; refusing to write.'
    }
}
if (-not $Contents['pgpemu_nrf52_plusplus_exp.ino'].Contains('pgp-adv7-s430-fix10')) {
    throw 'Build tag validation failed; refusing to write.'
}

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$Written = @()
try {
    foreach ($Name in $ModifiedFiles) {
        $Path = Join-Path $Root $Name
        Copy-Item -LiteralPath $Path -Destination ($Path + $BackupSuffix)
    }
    foreach ($Name in $ModifiedFiles) {
        $Path = Join-Path $Root $Name
        $Temp = $Path + '.advtoggle7.tmp'
        [System.IO.File]::WriteAllText($Temp, $Contents[$Name], $Utf8NoBom)
        Move-Item -LiteralPath $Temp -Destination $Path -Force
        $Written += $Name
    }
    foreach ($Name in $NewFiles) {
        $Source = Join-Path $SourceDir $Name
        $Dest = Join-Path $Root $Name
        if (-not (Test-Path -LiteralPath $Dest)) {
            Copy-Item -LiteralPath $Source -Destination $Dest
            $Written += $Name
        }
    }
    $Manifest = @(
        'build=pgp-adv7-s430-fix10',
        ('modified=' + ($ModifiedFiles -join ',')),
        ('new=' + ($NewFiles -join ',')),
        ('backupSuffix=' + $BackupSuffix)
    ) -join "`n"
    [System.IO.File]::WriteAllText($ManifestPath, $Manifest + "`n", $Utf8NoBom)
} catch {
    Write-Host 'Write failed; attempting rollback from backups...'
    foreach ($Name in $ModifiedFiles) {
        $Path = Join-Path $Root $Name
        $Backup = $Path + $BackupSuffix
        if (Test-Path -LiteralPath $Backup) {
            Copy-Item -LiteralPath $Backup -Destination $Path -Force
        }
    }
    foreach ($Name in $NewFiles) {
        $Dest = Join-Path $Root $Name
        if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Force }
    }
    if (Test-Path -LiteralPath $ManifestPath) { Remove-Item -LiteralPath $ManifestPath -Force }
    throw
}

Write-Host 'pgp-adv7-s430-fix10 applied successfully.'
Write-Host 'Backups use suffix .bak-advtoggle7. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix10, upload Seeed XIAO nRF52840 + S140 7.3.0.'
