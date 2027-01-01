# Incremental fix10 -> fix12 (short tag pgp-adv7-s430-fix12),
# amended compile-fix edition. Handles BOTH states:
#  A) broken fix12 already applied (first fix12 script): transforms
#     it in place to corrected fix12, same build tag. Backup suffix
#     .bak-fix12-broken (the original .bak-fix12 is left alone).
#  B) still on fix10: applies corrected fix12 directly. Backup
#     suffix .bak-fix12.
# Compile errors fixed (Arduino 1.8.19, Seeed XIAO nRF52840,
# S140 7.3.0): the .ino has no
# 'using namespace Adafruit_LittleFS_Namespace;', so FILE_O_WRITE /
# FILE_O_READ must be fully qualified, and File::open needs its
# 2nd mode argument (root.open("/") -> root.open("/", ...READ)).
# fix10 on-device VERIFIED: sleep 7h10 credited, reward received,
# reconnect without initialize, duplicate sleep suppressed. Do NOT
# apply fix11 (advtoggle6 baseline diagnostic); fix12 builds on fix10.
# Remaining defect: after USB replug STATUS pairingStage=0; log shows
# 'Persist pair state open failed' / 'InternalFS unavailable', so pair
# state, sleep policy, and adv toggle do not persist across reboot.
# fix12 keeps ALL fix10 behavior (sleep430, 120 s adv, STATUS/ADV,
# LED off while connected, RAM dedupe) and adds only boot InternalFS
# diagnose/repair before the boot sequence loads pair state: list
# root files + used bytes, remove advtoggle7 upgrade files
# (/upgrade_settings.bin, /upgrade_stats.bin, /upgrade_events.bin,
# /upgrade_log.bin; NOT /sleep_dedupe.bin, fix10 dedupe uses it),
# probe with a 52-byte file (pair-state size), format ONLY if listing
# or probe fails. WARNING: format erases pair state, adv toggle, and
# sleep policy, so a fresh pair is required afterwards;
# pp_device_material.h is compile-time and unaffected.
# .ino only. Exact-match / unique-context; never reads or writes
# pp_device_material.h. No files written on any mismatch.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
if (-not (Test-Path -LiteralPath $Ino)) { throw "Missing file: $Ino" }
$script:Content = [IO.File]::ReadAllText($Ino).Replace("`r`n","`n")
function Replace-Exact {
  param([string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Content,[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "Ino expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Content = $script:Content.Replace($Old,$New)
}
$CorrectedWrite = 'file.open(path, Adafruit_LittleFS_Namespace::FILE_O_WRITE)'
$CorrectedRead = 'file.open(path, Adafruit_LittleFS_Namespace::FILE_O_READ)'
$CorrectedRoot = 'root.open("/", Adafruit_LittleFS_Namespace::FILE_O_READ)'
if ($script:Content.Contains($CorrectedWrite) -and
    $script:Content.Contains($CorrectedRead) -and
    $script:Content.Contains($CorrectedRoot)) {
  throw 'Sketch .ino is already corrected fix12. No files written.'
}
if ($script:Content.Contains('pgp-adv7-s430-fix12')) {
  # State A: broken fix12 already applied; fix the 3 compile errors.
  $Backup = $Ino + '.bak-fix12-broken'
  if (Test-Path -LiteralPath $Backup) {
    throw "Backup already exists; refusing to overwrite: $Backup"
  }
  Replace-Exact '  if (!file.open(path, FILE_O_WRITE)) return false;' '  if (!file.open(path, Adafruit_LittleFS_Namespace::FILE_O_WRITE)) return false;'
  Replace-Exact '  if (!file.open(path, FILE_O_READ)) return false;' '  if (!file.open(path, Adafruit_LittleFS_Namespace::FILE_O_READ)) return false;'
  Replace-Exact '  if (!root.open("/")) return false;' '  if (!root.open("/", Adafruit_LittleFS_Namespace::FILE_O_READ)) return false;'
} elseif ($script:Content.Contains('pgp-adv7-s430-fix10')) {
  # State B: still on fix10; apply corrected fix12 directly.
  $Backup = $Ino + '.bak-fix12'
  if (Test-Path -LiteralPath $Backup) {
    throw "Backup already exists; refusing to overwrite: $Backup"
  }
  Replace-Exact 'pgp-adv7-s430-fix10' 'pgp-adv7-s430-fix12'
  $FsRepair = @'
#include "pp_types.h"
#include "pp_plusplus_upgrade.h"
#include <Adafruit_LittleFS.h>
#include <InternalFileSystem.h>

// fix12 InternalFS diagnose/repair. Runs once at boot, before the
// original boot sequence loads pair state. Lists root files, removes
// advtoggle7 upgrade files (NOT /sleep_dedupe.bin: fix10 dedupe uses
// it), probes with a 52-byte file (pair-state size), and formats ONLY
// if listing/probe fails. Format erases pair state, advertising
// toggle, and sleep policy (fresh pair required);
// pp_device_material.h is compile-time and unaffected.
static bool fix12FsProbe()
{
  const char* path = "/fix12_probe.bin";
  InternalFS.remove(path);
  Adafruit_LittleFS_Namespace::File file(InternalFS);
  if (!file.open(path, Adafruit_LittleFS_Namespace::FILE_O_WRITE)) return false;
  uint8_t buffer[52];
  for (size_t i = 0; i < sizeof(buffer); ++i) buffer[i] = 0xA5;
  const size_t written = file.write(buffer, sizeof(buffer));
  file.close();
  if (written != sizeof(buffer)) return false;
  if (!file.open(path, Adafruit_LittleFS_Namespace::FILE_O_READ)) return false;
  const uint32_t size = file.size();
  file.close();
  InternalFS.remove(path);
  return size == sizeof(buffer);
}

static bool fix12FsList()
{
  Adafruit_LittleFS_Namespace::File root(InternalFS);
  if (!root.open("/", Adafruit_LittleFS_Namespace::FILE_O_READ)) return false;
  uint32_t used = 0;
  uint32_t count = 0;
  Adafruit_LittleFS_Namespace::File entry = root.openNextFile();
  while (entry) {
    Serial.print("FIX12 FS file: ");
    Serial.print(entry.name());
    Serial.print(" size=");
    Serial.println(entry.size());
    used += entry.size();
    count++;
    entry.close();
    entry = root.openNextFile();
  }
  root.close();
  Serial.print("FIX12 FS files=");
  Serial.print(count);
  Serial.print(" usedBytes=");
  Serial.println(used);
  return true;
}

static void fix12RepairInternalFs()
{
  Serial.begin(115200);
  Serial.println("FIX12 FS: begin");
  bool ok = InternalFS.begin();
  Serial.print("FIX12 FS: begin ok=");
  Serial.println(ok ? "yes" : "no");
  if (ok) ok = fix12FsList();
  if (ok) {
    const char* upgradeFiles[] = {"/upgrade_settings.bin",
                                  "/upgrade_stats.bin",
                                  "/upgrade_events.bin",
                                  "/upgrade_log.bin"};
    for (size_t i = 0; i < sizeof(upgradeFiles) / sizeof(upgradeFiles[0]);
         ++i) {
      if (InternalFS.remove(upgradeFiles[i])) {
        Serial.print("FIX12 FS: removed ");
        Serial.println(upgradeFiles[i]);
      }
    }
    ok = fix12FsProbe();
    Serial.print("FIX12 FS: probe ok=");
    Serial.println(ok ? "yes" : "no");
  }
  if (!ok) {
    Serial.println("FIX12 FS: WARNING formatting InternalFS; pair state, adv toggle and sleep policy will be erased, fresh pair required");
    const bool formatted = InternalFS.format();
    Serial.print("FIX12 FS: format ok=");
    Serial.println(formatted ? "yes" : "no");
    Serial.print("FIX12 FS: begin after format ok=");
    Serial.println(InternalFS.begin() ? "yes" : "no");
    fix12FsList();
    Serial.print("FIX12 FS: probe after format ok=");
    Serial.println(fix12FsProbe() ? "yes" : "no");
  }
  Serial.println("FIX12 FS: done");
}
'@.TrimEnd()
  Replace-Exact "#include `"pp_types.h`"`n#include `"pp_plusplus_upgrade.h`"" $FsRepair
  Replace-Exact '  ppRunBootSequence(makeAppBootRefs());' "  fix12RepairInternalFs();`n  ppRunBootSequence(makeAppBootRefs());"
} else {
  throw 'Sketch .ino is neither fix10 nor broken fix12 (build tag missing). No files written.'
}
if (-not $script:Content.Contains('pgp-adv7-s430-fix12')) {
  throw 'Build tag validation failed. No files written.'
}
if (-not $script:Content.Contains('fix12RepairInternalFs();')) {
  throw 'FS repair call validation failed. No files written.'
}
if (-not $script:Content.Contains($CorrectedWrite) -or
    -not $script:Content.Contains($CorrectedRead) -or
    -not $script:Content.Contains($CorrectedRoot)) {
  throw 'Compile-fix validation failed. No files written.'
}
if ($script:Content.Contains('file.open(path, FILE_O_') -or
    $script:Content.Contains('root.open("/")')) {
  throw 'Unqualified FILE_O_ / 1-arg open still present. No files written.'
}
Copy-Item -LiteralPath $Ino -Destination $Backup
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($Ino,$script:Content,$Utf8NoBom)
Write-Host 'pgp-adv7-s430-fix12 (compile-fixed) incremental applied successfully.'
Write-Host "Backup: $Backup. pp_device_material.h was not touched."
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix12, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Boot Serial must show FIX12 FS lines; format only happens if list/probe fails.'
Write-Host 'Then fresh pair if prompted, normal disconnect, USB replug: STATUS pairingStage must stay 3.'
Write-Host 'Log must show Persist pair state via markAuthComplete bytes=52 -> ok (not open failed).'
