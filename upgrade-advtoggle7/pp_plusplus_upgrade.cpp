// fix22: LED only. Game advertising = blue solid; web advertising
// = green blink 500 ms on / 500 ms off; connected or adv off = all
// off. LED_BUILTIN aliases LED_BLUE on XIAO nRF52840, so setRgb no
// longer OR-writes it (that would light blue during green blink).
// fix21: RES sequence game adv 120 s -> web adv 120 s -> all off;
// web session marked on connect (read-only page never writes, so
// fix20 web disconnect reset pairing to virgin). fix20: boot web GATT (writes still gated by
// Serial WEB ON). iOS Bluetooth Browser connected under fix19 but
// reported unknown service 9d3f0001: service was only added after
// WEB ON, so iOS GATT cache from earlier game-topology connections
// had no web service and no Service Changed indication forced a
// rediscovery. Stable boot topology keeps cache valid; computer/
// Android rediscover and were unaffected. First iOS connect after
// flashing may still need forget-device/Bluetooth toggle once.
// fix19: direct SoftDevice web advertising with error-code log.
// fix18 on-device: start retry=FAIL too, so Bluefruit start()
// fails inside sd_ble_gap_adv_set_configure/start with the
// inherited _adv_param (type/interval/fast-timeout already forced
// to defaults in fix17/18; remaining inherited fields are
// filter_policy/whitelist, primary/secondary PHY, channel mask,
// peer address). Bluefruit start() hides the SD error code, so
// fix19 configures/starts the web adv set directly via
// sd_ble_gap_adv_set_configure + sd_ble_gap_adv_start with clean
// params (connectable+scannable undirected, FP_ANY no whitelist,
// 1M PHY, all channels, no peer, 20 ms, 120 s SD duration) and
// logs both error codes + handle. Packet bytes unchanged
// (flags + web UUID128, name in scan response). Bluefruit
// Advertising object params are no longer touched for web adv,
// so game advertising config stays exactly as ppStartAdvertising
// set it; restore stops the SD adv set, then game adv re-arms
// through the normal callback. Game packet is 28/31 bytes, so
// the web UUID128 (18 bytes) cannot be appended to it; the
// swapped packet remains necessary.
// fix18: WEB ON advertising start fallback (fix17 start=FAIL)
// fix17: WEB ON advertising made explicit/diagnosable: connectable+
// scannable type, fast interval for the whole 120 s window, checked
// addFlags/addService/addName/start return values + byte counts in
// log. fix16 packet was byte-identical to fix14 yet Chrome (service
// filter) did not find it; fix14 success was acceptAllDevices, so
// inherited adv type/interval/fast-timeout from the game config is
// the suspect, not the packet bytes. Battery ADC paused while web
// adv is active (only loop work fix15 added near advertising).
// fix16: restore fix14 WEB ON advertising (flags + web UUID128,
// name in scan response); fix15 name+UUID packet was not found by
// computer Chrome. Adds stats reset (web + Serial RESET STATS).
// fix15: catch stats/strategy, battery, ADV countdown, LED off.
// fix14: advertise web service UUID while WEB ON (Bluefy fix),
// on top of fix13 Web Bluetooth re-added on verified fix12, gated.
//
// fix12 verified on device: pairing persists across power cycle
// (pairingStage=3), direct reconnect, sleep 7h10 + reward, dedupe.
// Root cause of fix6-fix10 reconnect stalls was InternalFS write
// failure (pair state never persisted), not the web GATT topology.
//
// fix13 keeps the fix10/fix12 game path exactly and adds:
//  - Web GATT service registered ONLY after Serial "WEB ON" while
//    disconnected (default boot topology = fix12, web=off).
//    "WEB OFF" disables web writes; reboot (RES) removes the
//    service from the GATT table entirely.
//  - Web status/settings: sleep actual minutes adjustable
//    (91-720, default 430), ADV ON/OFF, clear pairing, RAM stats
//    (connections/disconnects/web sessions/uptime).
//  - Settings persist in ONE small file (/web13_settings.bin,
//    16 bytes), written only on explicit save while no game
//    session is active. No stats/event files (InternalFS space
//    was the root cause; keep file count/size minimal).
//  - Web session isolation: a web connection never arms sleep
//    generation or clears pairing on disconnect (lifecycle tail).
//  - Sleep dedupe unchanged: RAM in reconnect path, file IO only
//    on disconnected loop ticks.
//  - LED off while connected (game or web), as fix10/fix12.
// Attribute table stays 8192; UUID128 count 40 -> 46 for the web
// service + 4 characteristics (registered only on WEB ON).
//
// fix14: iOS Bluefy connect button did nothing with fix13. The page
// filters requestDevice by services:[web UUID], but the firmware
// never advertised that UUID, so no device ever matched the picker.
// While WEB ON (game disconnected by definition), the advertising
// packet is temporarily swapped to flags + web service UUID
// (3 + 18 = 21 of 31 bytes) and the scan response to the device
// name. Original game adv/scan-response bytes are saved first and
// restored on WEB OFF and automatically after a web session
// disconnects, so game advertising is byte-identical when web is
// off. Each web use therefore needs a fresh Serial WEB ON.
#include <Arduino.h>
#include <bluefruit.h>
#include <ble_gap.h>
#include <Adafruit_LittleFS.h>
#include <InternalFileSystem.h>
#include <string.h>
#include <stdlib.h>

#include "pp_plusplus_upgrade.h"
#include "pp_identity_profile.h"

using namespace Adafruit_LittleFS_Namespace;

namespace {

constexpr char kSleepDedupePath[] = "/sleep_dedupe.bin";
constexpr uint32_t kSleepDedupeMagic = 0x534c5044UL;  // SLPD
constexpr uint16_t kVersion = 1;
constexpr uint16_t kSleepActualDefaultMinutes = 430;  // 7h10 default
constexpr uint16_t kSleepAwakeDiffMinutes = 103;  // 24 pre + 79 post
constexpr uint16_t kSleepEndMinuteTaipei = 420;  // 07:00

struct PersistedSleepDedupe {
  uint32_t magic;
  uint16_t version;
  uint16_t size;
  uint32_t lastSessionEnd;
  uint32_t lastSessionDateKey;
  uint32_t suppressedDuplicates;
};

PpUpgradeCallbacks gCallbacks = {};
bool gBegun = false;
bool gLoopAnnounced = false;
uint32_t gBootAt = 0;
char gSerialLine[64] = {};
uint8_t gSerialLen = 0;

// Sleep dedupe RAM state. Loaded once while disconnected; saved only
// while disconnected. Never touched by file IO in the game path.
bool gSleepDedupeLoaded = false;
bool gSleepDedupeDirty = false;
uint32_t gLastSleepSessionEnd = 0;
uint32_t gLastSleepSessionDateKey = 0;
uint32_t gSuppressedSleepDuplicates = 0;

// fix13 web/settings state (RAM; one tiny settings file).
constexpr char kWebSettingsPath[] = "/web13_settings.bin";
constexpr uint32_t kWebSettingsMagic = 0x57454231UL;  // WEB1
uint16_t gSleepActualMinutes = kSleepActualDefaultMinutes;
bool gWebSettingsLoaded = false;
bool gWebSettingsDirty = false;
bool gWebRegistered = false;
bool gWebEnabled = false;
bool gWebSessionActive = false;
bool gWebSessionEnded = false;
bool gWebAdvActive = false;        // adv packet currently swapped
uint8_t gWebAdvSdHandle = 0;       // fix19: SD adv set handle in use
bool gWebAdvSdRunning = false;     // fix19: started via direct SD call
bool gWebAdvRestorePending = false;
bool gSavedAdvValid = false;
uint8_t gSavedAdvData[31] = {};
uint8_t gSavedAdvLen = 0;
uint8_t gSavedScanData[31] = {};
uint8_t gSavedScanLen = 0;
bool gPairingResetRequested = false;
bool gPendingClearPairing = false;
bool gPendingResetStats = false;  // fix16
int8_t gPendingAdv = -1;  // -1 none, 0 off, 1 on
uint32_t gStatConnections = 0;
uint32_t gStatDisconnects = 0;
uint32_t gStatWebSessions = 0;
uint32_t gLastStatusNotifyAt = 0;
// fix15: catch strategy 0=ALL 1=NEW 2=OLD; RAM stats (this boot).
uint8_t gCatchStrategy = 0;
uint32_t gStatCaught = 0;
uint32_t gStatFled = 0;
uint32_t gStatSpins = 0;
uint8_t gPendingOutcomeKind = 0;  // PpUpgradePromptKind awaiting ack
uint32_t gPendingOutcomeAt = 0;
uint32_t gAdvDeadlineAt = 0;
bool gAdvDeadlineArmed = false;
uint16_t gBatteryMv = 0;
uint32_t gBatteryMeasuredAt = 0;
uint32_t gLedForceOffAt = 0;
// fix21 RES sequence: 0 idle, 1 game window, 2 web window, 3 done.
uint8_t gSeqPhase = 0;
uint32_t gSeqDeadlineAt = 0;

struct PersistedWebSettings {
  uint32_t magic;
  uint16_t version;
  uint16_t size;
  uint16_t sleepActualMinutes;
  uint16_t catchStrategy;  // fix15 (was reserved in v1)
  uint32_t checksum;
};

uint16_t sleepWindowMinutes() {
  return gSleepActualMinutes + kSleepAwakeDiffMinutes;
}
uint16_t sleepStartMinuteTaipei() {
  const int32_t start = 420 - static_cast<int32_t>(sleepWindowMinutes());
  return static_cast<uint16_t>(((start % 1440) + 1440) % 1440);
}
void printSleepWindow() {
  const uint16_t start = sleepStartMinuteTaipei();
  if (start / 60 < 10) Serial.print('0');
  Serial.print(start / 60);
  Serial.print(':');
  if (start % 60 < 10) Serial.print('0');
  Serial.print(start % 60);
}

uint32_t sleepSessionDateKey(uint32_t sessionEnd) {
  if (sessionEnd == 0) return 0;
  constexpr uint32_t kTaipeiOffsetSeconds = 8UL * 60UL * 60UL;
  constexpr uint32_t kDaySeconds = 24UL * 60UL * 60UL;
  return (sessionEnd + kTaipeiOffsetSeconds) / kDaySeconds;
}

void loadSleepDedupeOnce() {
  if (gSleepDedupeLoaded) return;
  gSleepDedupeLoaded = true;  // one attempt only, disconnected loop
  File file(InternalFS);
  if (!file.open(kSleepDedupePath, FILE_O_READ)) return;
  PersistedSleepDedupe record = {};
  const uint32_t readLen =
      file.read(reinterpret_cast<uint8_t*>(&record), sizeof(record));
  file.close();
  if (readLen == sizeof(record) && record.magic == kSleepDedupeMagic &&
      record.version == kVersion && record.size == sizeof(record)) {
    // Do not overwrite a session recorded in RAM before the load ran.
    if (gLastSleepSessionDateKey == 0) {
      gLastSleepSessionEnd = record.lastSessionEnd;
      gLastSleepSessionDateKey = record.lastSessionDateKey;
    }
    if (record.suppressedDuplicates > gSuppressedSleepDuplicates) {
      gSuppressedSleepDuplicates = record.suppressedDuplicates;
    }
  }
}

void saveSleepDedupeIfDirty() {
  if (!gSleepDedupeDirty) return;
  gSleepDedupeDirty = false;
  PersistedSleepDedupe record = {};
  record.magic = kSleepDedupeMagic;
  record.version = kVersion;
  record.size = sizeof(record);
  record.lastSessionEnd = gLastSleepSessionEnd;
  record.lastSessionDateKey = gLastSleepSessionDateKey;
  record.suppressedDuplicates = gSuppressedSleepDuplicates;
  InternalFS.remove(kSleepDedupePath);
  File file(InternalFS);
  if (!file.open(kSleepDedupePath, FILE_O_WRITE)) return;
  file.write(reinterpret_cast<const uint8_t*>(&record), sizeof(record));
  file.close();
}

void loadWebSettingsOnce() {
  if (gWebSettingsLoaded) return;
  gWebSettingsLoaded = true;  // one attempt, disconnected loop only
  File file(InternalFS);
  if (!file.open(kWebSettingsPath, FILE_O_READ)) return;
  PersistedWebSettings record = {};
  const uint32_t readLen =
      file.read(reinterpret_cast<uint8_t*>(&record), sizeof(record));
  file.close();
  if (readLen == sizeof(record) && record.magic == kWebSettingsMagic &&
      record.size == sizeof(record) &&
      record.sleepActualMinutes >= 91 &&
      record.sleepActualMinutes <= 720 &&
      ((record.version == 1 &&
        record.checksum == (kWebSettingsMagic ^ record.sleepActualMinutes)) ||
       (record.version == 2 && record.catchStrategy <= 2 &&
        record.checksum == (kWebSettingsMagic ^ record.sleepActualMinutes ^
                            (static_cast<uint32_t>(record.catchStrategy) << 8))))) {
    gSleepActualMinutes = record.sleepActualMinutes;
    if (record.version == 2) gCatchStrategy = record.catchStrategy;
  }
}

void saveWebSettingsIfDirty() {
  if (!gWebSettingsDirty) return;
  gWebSettingsDirty = false;
  PersistedWebSettings record = {};
  record.magic = kWebSettingsMagic;
  record.version = 2;
  record.size = sizeof(record);
  record.sleepActualMinutes = gSleepActualMinutes;
  record.catchStrategy = gCatchStrategy;
  record.checksum = kWebSettingsMagic ^ gSleepActualMinutes ^
                    (static_cast<uint32_t>(gCatchStrategy) << 8);
  InternalFS.remove(kWebSettingsPath);
  File file(InternalFS);
  if (!file.open(kWebSettingsPath, FILE_O_WRITE)) {
    Serial.println("Web settings save failed (InternalFS)");
    return;
  }
  file.write(reinterpret_cast<const uint8_t*>(&record), sizeof(record));
  file.close();
  Serial.print("Web settings saved sleepActualMinutes=");
  Serial.println(gSleepActualMinutes);
}

void setRgb(bool red, bool green, bool blue) {
#ifdef LED_RED
  pinMode(LED_RED, OUTPUT);
  digitalWrite(LED_RED, red ? LOW : HIGH);
#endif
#ifdef LED_GREEN
  pinMode(LED_GREEN, OUTPUT);
  digitalWrite(LED_GREEN, green ? LOW : HIGH);
#endif
#ifdef LED_BLUE
  pinMode(LED_BLUE, OUTPUT);
  digitalWrite(LED_BLUE, blue ? LOW : HIGH);
#endif
#if !defined(LED_BLUE)
  // Fallback only when no RGB blue pin exists. On XIAO nRF52840
  // LED_BUILTIN is the blue channel itself; writing it here would
  // force blue on whenever green/red is requested (fix22).
  pinMode(LED_BUILTIN, OUTPUT);
  digitalWrite(LED_BUILTIN, blue ? LOW : HIGH);
#endif
}

void updateLed() {
  // fix22: connected or adv off = all off. Game advertising =
  // blue solid. Web advertising (gWebAdvActive, packet swapped) =
  // green blink 500 ms on / 500 ms off. GPIO only on state change;
  // blink phase is part of the state. Called every loop tick.
  static int8_t lastState = -1;
  const bool connected = gCallbacks.connected && gCallbacks.connected();
  const bool advertising =
      gCallbacks.advertisingEnabled && gCallbacks.advertisingEnabled();
  int8_t state = 0;  // 0 off, 1 blue solid, 2 green off-phase, 3 green on
  if (!connected && advertising) {
    if (gWebAdvActive) {
      state = ((millis() / 500UL) % 2UL == 0UL) ? 3 : 2;
    } else {
      state = 1;
    }
  }
  if (state == lastState) return;
  lastState = state;
  setRgb(false, state == 3, state == 1);
}

uint16_t advRemainingSeconds() {
  if (!gAdvDeadlineArmed) return 0;
  const int32_t remainMs = static_cast<int32_t>(gAdvDeadlineAt - millis());
  if (remainMs <= 0) return 0;
  return static_cast<uint16_t>((remainMs + 999) / 1000);
}

void measureBatteryIfDue() {
  if (millis() - gBatteryMeasuredAt < 5000 && gBatteryMeasuredAt != 0) return;
  gBatteryMeasuredAt = millis();
#if defined(PIN_VBAT)
#ifdef VBAT_ENABLE
  pinMode(VBAT_ENABLE, OUTPUT);
  digitalWrite(VBAT_ENABLE, LOW);
#endif
  analogReadResolution(12);
  const uint32_t raw = analogRead(PIN_VBAT);
#ifdef VBAT_ENABLE
  pinMode(VBAT_ENABLE, INPUT);
#endif
  // XIAO divider assumed 2.0x, 3.3 V ref; implausible -> 0 (unmeasured).
  const uint32_t mv = raw * 3300UL / 4096UL * 2UL;
  gBatteryMv = (mv >= 2500 && mv <= 4500) ? static_cast<uint16_t>(mv) : 0;
#else
  gBatteryMv = 0;
#endif
}

void printStatus() {
  Serial.print("PGP status build=");
  Serial.print(gCallbacks.buildTag ? gCallbacks.buildTag : "unknown");
  Serial.print(" uptime_s=");
  Serial.print((millis() - gBootAt) / 1000);
  Serial.print(" adv=");
  Serial.print(gCallbacks.advertisingEnabled &&
                       gCallbacks.advertisingEnabled()
                   ? "ON"
                   : "OFF");
  Serial.print(" connected=");
  Serial.print(gCallbacks.connected && gCallbacks.connected() ? "yes" : "no");
  Serial.print(" pairingStage=");
  Serial.print(gCallbacks.pairingStage ? gCallbacks.pairingStage() : 0);
  Serial.print(" web=");
  Serial.print(!gWebRegistered ? "off" : (gWebEnabled ? "ready" : "disabled"));
  Serial.print(" battery_mV=");
  Serial.print(gBatteryMv);
  Serial.print(" usb=");
  Serial.print(((NRF_POWER->USBREGSTATUS &
                 POWER_USBREGSTATUS_VBUSDETECT_Msk) != 0) ||
                       static_cast<bool>(Serial)
                   ? "yes"
                   : "no");
  Serial.print(" lowBattery=no identitySlot=");
  Serial.print(PP_IDENTITY_SLOT);
  Serial.print(" desiredSlot=");
  Serial.print(PP_IDENTITY_SLOT);
  Serial.print(" sleepActualTargetMin=");
  Serial.print(gSleepActualMinutes);
  Serial.print(" sleepWindowMin=");
  Serial.print(sleepWindowMinutes());
  Serial.print(" sleepStartTaipei=");
  printSleepWindow();
  Serial.print(" sleepEndTaipei=07:00");
  Serial.print(" lastSleepSessionEnd=0x");
  Serial.print(gLastSleepSessionEnd, HEX);
  Serial.print(" suppressedSleepDuplicates=");
  Serial.print(gSuppressedSleepDuplicates);
  Serial.print(" strategy=");
  Serial.print(gCatchStrategy == 1 ? "NEW" : (gCatchStrategy == 2 ? "OLD" : "ALL"));
  Serial.print(" caught=");
  Serial.print(gStatCaught);
  Serial.print(" fled=");
  Serial.print(gStatFled);
  Serial.print(" spins=");
  Serial.print(gStatSpins);
  Serial.print(" advRemain_s=");
  Serial.println(advRemainingSeconds());
}

// fix16: reset catch stats shown on web page (RAM only).
void resetCatchStats() {
  gStatCaught = 0;
  gStatFled = 0;
  gStatSpins = 0;
  gStatDisconnects = 0;
  gPendingOutcomeKind = 0;
}

// ---- Web Bluetooth GATT (registered only on Serial WEB ON) ----
BLEService gWebService("9d3f0001-6c2a-4f1e-9a10-7b6c5d4e3f20");
BLECharacteristic gWebSettingsChar("9d3f0002-6c2a-4f1e-9a10-7b6c5d4e3f20");
BLECharacteristic gWebStatusChar("9d3f0003-6c2a-4f1e-9a10-7b6c5d4e3f20");
BLECharacteristic gWebCommandChar("9d3f0004-6c2a-4f1e-9a10-7b6c5d4e3f20");
BLECharacteristic gWebInfoChar("9d3f0006-6c2a-4f1e-9a10-7b6c5d4e3f20");

void markWebSession() {
  if (!gWebSessionActive) {
    gWebSessionActive = true;
    gStatWebSessions++;
    Serial.println("Web Bluetooth session started");
  }
}

void publishWebSettings() {
  uint8_t buf[8] = {};
  buf[0] = 1;
  buf[1] = gSleepActualMinutes & 0xFF;
  buf[2] = gSleepActualMinutes >> 8;
  const uint16_t window = sleepWindowMinutes();
  buf[3] = window & 0xFF;
  buf[4] = window >> 8;
  const uint16_t start = sleepStartMinuteTaipei();
  buf[5] = start & 0xFF;
  buf[6] = start >> 8;
  buf[7] = gCatchStrategy;
  gWebSettingsChar.write(buf, sizeof(buf));
}

void publishWebStatus() {
  uint8_t buf[52] = {};
  buf[0] = 2;
  buf[1] = (gCallbacks.advertisingEnabled &&
            gCallbacks.advertisingEnabled()) ? 1 : 0;
  buf[2] = gCallbacks.pairingStage ? gCallbacks.pairingStage() : 0;
  buf[3] = !gWebRegistered ? 0 : (gWebEnabled ? 1 : 2);
  buf[4] = gSleepActualMinutes & 0xFF;
  buf[5] = gSleepActualMinutes >> 8;
  const uint16_t window = sleepWindowMinutes();
  buf[6] = window & 0xFF;
  buf[7] = window >> 8;
  const uint32_t uptime = (millis() - gBootAt) / 1000;
  memcpy(buf + 8, &uptime, 4);
  memcpy(buf + 12, &gStatConnections, 4);
  memcpy(buf + 16, &gStatDisconnects, 4);
  memcpy(buf + 20, &gStatWebSessions, 4);
  memcpy(buf + 24, &gLastSleepSessionEnd, 4);
  memcpy(buf + 28, &gSuppressedSleepDuplicates, 4);
  const uint16_t advRemain = advRemainingSeconds();
  memcpy(buf + 32, &advRemain, 2);
  memcpy(buf + 34, &gBatteryMv, 2);
  buf[36] = gCatchStrategy;
  memcpy(buf + 40, &gStatCaught, 4);
  memcpy(buf + 44, &gStatFled, 4);
  memcpy(buf + 48, &gStatSpins, 4);
  gWebStatusChar.write(buf, sizeof(buf));
  if (gWebSessionActive) gWebStatusChar.notify(buf, sizeof(buf));
}

void webSettingsWriteCallback(uint16_t connHandle,
                              BLECharacteristic* chr, uint8_t* data,
                              uint16_t len) {
  (void)connHandle; (void)chr;
  if (!gWebEnabled) return;
  markWebSession();
  if (len < 3 || data[0] != 1) return;
  const uint16_t minutes = data[1] | (data[2] << 8);
  if (minutes < 91 || minutes > 720) {
    Serial.println("Web settings rejected: sleep minutes out of 91-720");
    publishWebSettings();
    return;
  }
  gSleepActualMinutes = minutes;
  gWebSettingsDirty = true;  // saved in loop, not in BLE callback
  publishWebSettings();
  publishWebStatus();
  Serial.print("Web settings sleepActualMinutes=");
  Serial.println(minutes);
}

void webCommandWriteCallback(uint16_t connHandle,
                             BLECharacteristic* chr, uint8_t* data,
                             uint16_t len) {
  (void)connHandle; (void)chr;
  if (!gWebEnabled || len < 2) return;
  markWebSession();
  if (data[0] == 1) {
    gPendingAdv = data[1] ? 1 : 0;  // executed in loop
  } else if (data[0] == 2 && data[1] == 0xA5) {
    gPendingClearPairing = true;  // executed in loop
  } else if (data[0] == 4 && data[1] == 0xA5) {
    gPendingResetStats = true;  // executed in loop
  } else if (data[0] == 3 && data[1] <= 2) {
    gCatchStrategy = data[1];
    gWebSettingsDirty = true;  // saved in loop, not in BLE callback
    publishWebSettings();
    publishWebStatus();
  }
}

bool registerWebService() {
  if (gWebRegistered) return true;
  err_t err = gWebService.begin();
  if (err != ERROR_NONE) {
    Serial.print("Web service begin failed err=");
    Serial.println(err);
    return false;
  }
  gWebSettingsChar.setProperties(CHR_PROPS_READ | CHR_PROPS_WRITE);
  gWebSettingsChar.setPermission(SECMODE_OPEN, SECMODE_OPEN);
  gWebSettingsChar.setFixedLen(8);
  gWebSettingsChar.setWriteCallback(webSettingsWriteCallback);
  err = gWebSettingsChar.begin();
  if (err != ERROR_NONE) { Serial.println("Web settings char begin failed"); return false; }
  gWebStatusChar.setProperties(CHR_PROPS_READ | CHR_PROPS_NOTIFY);
  gWebStatusChar.setPermission(SECMODE_OPEN, SECMODE_NO_ACCESS);
  gWebStatusChar.setFixedLen(52);
  err = gWebStatusChar.begin();
  if (err != ERROR_NONE) { Serial.println("Web status char begin failed"); return false; }
  gWebCommandChar.setProperties(CHR_PROPS_WRITE);
  gWebCommandChar.setPermission(SECMODE_NO_ACCESS, SECMODE_OPEN);
  gWebCommandChar.setFixedLen(2);
  gWebCommandChar.setWriteCallback(webCommandWriteCallback);
  err = gWebCommandChar.begin();
  if (err != ERROR_NONE) { Serial.println("Web command char begin failed"); return false; }
  gWebInfoChar.setProperties(CHR_PROPS_READ);
  gWebInfoChar.setPermission(SECMODE_OPEN, SECMODE_NO_ACCESS);
  gWebInfoChar.setFixedLen(24);
  err = gWebInfoChar.begin();
  if (err != ERROR_NONE) { Serial.println("Web info char begin failed"); return false; }
  char info[24] = {};
  const char* tag = gCallbacks.buildTag ? gCallbacks.buildTag : "unknown";
  strncpy(info, tag, sizeof(info) - 1);
  gWebInfoChar.write(reinterpret_cast<const uint8_t*>(info), sizeof(info));
  publishWebSettings();
  publishWebStatus();
  gWebRegistered = true;
  return true;
}

void saveGameAdvDataOnce() {
  if (gSavedAdvValid) return;
  gSavedAdvLen = Bluefruit.Advertising.count();
  if (gSavedAdvLen > sizeof(gSavedAdvData)) gSavedAdvLen = sizeof(gSavedAdvData);
  memcpy(gSavedAdvData, Bluefruit.Advertising.getData(), gSavedAdvLen);
  gSavedScanLen = Bluefruit.ScanResponse.count();
  if (gSavedScanLen > sizeof(gSavedScanData)) gSavedScanLen = sizeof(gSavedScanData);
  memcpy(gSavedScanData, Bluefruit.ScanResponse.getData(), gSavedScanLen);
  gSavedAdvValid = true;
  Serial.print("Web adv: saved game adv bytes=");
  Serial.print(gSavedAdvLen);
  Serial.print(" scan bytes=");
  Serial.println(gSavedScanLen);
}

bool startWebAdvertising() {
  saveGameAdvDataOnce();
  gWebAdvActive = true;  // from here restore must run on any failure
  Bluefruit.Advertising.stop();
  // fix19: packet bytes identical to fix14/fix16 (flags + web
  // UUID128 = 21/31, name in scan response), built with the
  // Bluefruit helpers, but configured/started directly on the
  // SoftDevice. fix17/18 proved Bluefruit.Advertising.start()
  // fails (start=FAIL, retry=FAIL) even with default type/
  // interval/fast-timeout, and it hides the SD error code.
  // Inherited _adv_param fields (filter_policy/whitelist, PHY,
  // channel mask, peer address) are the remaining suspects, so
  // use clean params here and log configure/start error codes.
  // Do not touch Bluefruit Advertising params (setType/
  // setInterval/setFastTimeout/restartOnDisconnect) so the game
  // advertising configuration is left exactly as set up.
  Bluefruit.Advertising.clearData();
  const bool flagsOk = Bluefruit.Advertising.addFlags(
      BLE_GAP_ADV_FLAGS_LE_ONLY_GENERAL_DISC_MODE);
  const bool serviceOk = Bluefruit.Advertising.addService(gWebService);
  Bluefruit.ScanResponse.clearData();
  const bool nameOk = Bluefruit.ScanResponse.addName();
  delay(20);

  ble_gap_adv_params_t params;
  memset(&params, 0, sizeof(params));
  params.properties.type =
      BLE_GAP_ADV_TYPE_CONNECTABLE_SCANNABLE_UNDIRECTED;
  params.p_peer_addr = NULL;
  params.interval = 32;        // 20 ms, units of 0.625 ms
  params.duration = 12000;     // 120 s, units of 10 ms (SD stops)
  params.max_adv_evts = 0;
  // channel_mask all zero = all three channels enabled.
  params.filter_policy = BLE_GAP_ADV_FP_ANY;  // no whitelist filter
  params.primary_phy = BLE_GAP_PHY_1MBPS;
  params.secondary_phy = BLE_GAP_PHY_1MBPS;
  params.scan_req_notification = 0;

  ble_gap_adv_data_t advData;
  advData.adv_data.p_data = Bluefruit.Advertising.getData();
  advData.adv_data.len = Bluefruit.Advertising.count();
  advData.scan_rsp_data.p_data = Bluefruit.ScanResponse.getData();
  advData.scan_rsp_data.len = Bluefruit.ScanResponse.count();

  // Bluefruit owns adv set handle 0 (first configured set); reuse
  // it so no second adv set is needed. If that is rejected, try
  // a fresh set (NOT_SET) and log both error codes either way.
  uint32_t cfgErr = 0xFFFFFFFFUL;
  uint32_t startErr = 0xFFFFFFFFUL;
  bool startOk = false;
  const uint8_t handles[2] = {0, BLE_GAP_ADV_SET_HANDLE_NOT_SET};
  for (int attempt = 0; attempt < 2 && !startOk; ++attempt) {
    uint8_t handle = handles[attempt];
    cfgErr = sd_ble_gap_adv_set_configure(&handle, &advData, &params);
    startErr = 0xFFFFFFFFUL;
    if (cfgErr == 0) {
      // conn_cfg_tag 1 = BLE_CONN_CFG_TAG_DEFAULT.
      startErr = sd_ble_gap_adv_start(handle, 1);
    }
    Serial.print("Web adv: sd attempt=");
    Serial.print(attempt);
    Serial.print(" handle=");
    Serial.print(handle);
    Serial.print(" cfgErr=0x");
    Serial.print(cfgErr, HEX);
    Serial.print(" startErr=0x");
    Serial.println(startErr, HEX);
    if (cfgErr == 0 && startErr == 0) {
      gWebAdvSdHandle = handle;
      gWebAdvSdRunning = true;
      startOk = true;
    }
  }
  if (!startOk) {
    // Last resort: the Bluefruit path, in case the adv set is
    // owned differently than assumed above.
    startOk = Bluefruit.Advertising.start(120);
    Serial.print("Web adv: bluefruit start fallback=");
    Serial.println(startOk ? "ok" : "FAIL");
  }
  Serial.print("Web adv: flags=");
  Serial.print(flagsOk ? "ok" : "FAIL");
  Serial.print(" service=");
  Serial.print(serviceOk ? "ok" : "FAIL");
  Serial.print(" name=");
  Serial.print(nameOk ? "ok" : "FAIL");
  Serial.print(" start=");
  Serial.print(startOk ? "ok" : "FAIL");
  Serial.print(" advBytes=");
  Serial.print(Bluefruit.Advertising.count());
  Serial.print(" scanBytes=");
  Serial.println(Bluefruit.ScanResponse.count());
  if (!flagsOk || !serviceOk || !nameOk || !startOk) return false;
  Serial.println("Web adv: advertising web service UUID for Bluefy/Chrome");
  return true;
}

void restoreGameAdvertising(const char* reason, bool rearmGame = false) {
  if (!gWebAdvActive) return;
  gWebAdvActive = false;
  gWebAdvRestorePending = false;
  if (gWebAdvSdRunning) {
    // fix19: web adv was started directly on the SoftDevice, so
    // Bluefruit.Advertising.stop() alone would not stop it.
    const uint32_t stopErr = sd_ble_gap_adv_stop(gWebAdvSdHandle);
    Serial.print("Web adv: sd stop handle=");
    Serial.print(gWebAdvSdHandle);
    Serial.print(" err=0x");
    Serial.println(stopErr, HEX);
    gWebAdvSdRunning = false;
  }
  Bluefruit.Advertising.stop();
  if (gSavedAdvValid) {
    Bluefruit.Advertising.clearData();
    Bluefruit.Advertising.setData(gSavedAdvData, gSavedAdvLen);
    Bluefruit.ScanResponse.clearData();
    Bluefruit.ScanResponse.setData(gSavedScanData, gSavedScanLen);
  }
  Serial.print("Web adv: game advertising restored via ");
  Serial.println(reason);
  // fix21: default all advertising OFF after web window; only
  // explicit rearm restarts the game window.
  if (gCallbacks.setAdvertising) gCallbacks.setAdvertising(rearmGame, reason);
}

bool startWebWindow(const char* reason) {
  if (!registerWebService()) return false;
  gWebEnabled = true;
  publishWebSettings();
  publishWebStatus();
  if (gCallbacks.setAdvertising) gCallbacks.setAdvertising(true, reason);
  if (!startWebAdvertising()) {
    gWebEnabled = false;
    restoreGameAdvertising("web-adv-failed");
    return false;
  }
  Serial.println("Web Bluetooth ready; open web-bluetooth.html and connect");
  return true;
}

void handleSerialCommand(char* line) {
  for (char* p = line; *p; ++p) {
    if (*p >= 'a' && *p <= 'z') *p = *p - 'a' + 'A';
  }
  if (strcmp(line, "STATUS") == 0) {
    printStatus();
  } else if (strcmp(line, "ADV ON") == 0) {
    if (gCallbacks.setAdvertising) gCallbacks.setAdvertising(true, "serial");
  } else if (strcmp(line, "ADV OFF") == 0) {
    if (gCallbacks.setAdvertising) gCallbacks.setAdvertising(false, "serial");
  } else if (strcmp(line, "WEB ON") == 0) {
    if (gCallbacks.connected && gCallbacks.connected()) {
      Serial.println("WEB ON rejected while connected; disconnect first");
    } else if (registerWebService()) {
      gWebEnabled = true;
      publishWebSettings();
      publishWebStatus();
      if (gCallbacks.setAdvertising) gCallbacks.setAdvertising(true, "web-on");
      if (startWebAdvertising()) {
        Serial.println("Web Bluetooth ready; open web-bluetooth.html and connect");
      } else {
        gWebEnabled = false;
        restoreGameAdvertising("web-adv-failed");
        Serial.println("Web Bluetooth unavailable (adv swap failed)");
      }
    } else {
      Serial.println("Web Bluetooth unavailable (registration failed)");
    }
  } else if (strcmp(line, "WEB OFF") == 0) {
    gWebEnabled = false;
    restoreGameAdvertising("web-off");
    Serial.println("Web Bluetooth writes disabled; reboot (RES) removes service");
  } else if (strncmp(line, "SET SLEEP_MINUTES ", 18) == 0) {
    const long minutes = atol(line + 18);
    if (minutes < 91 || minutes > 720) {
      Serial.println("Rejected: sleep minutes must be 91-720");
    } else {
      gSleepActualMinutes = static_cast<uint16_t>(minutes);
      gWebSettingsDirty = true;
      if (gWebRegistered) { publishWebSettings(); publishWebStatus(); }
      Serial.print("sleepActualMinutes=");
      Serial.println(gSleepActualMinutes);
    }
  } else if (strncmp(line, "SET STRATEGY ", 13) == 0) {
    if (strcmp(line + 13, "ALL") == 0) gCatchStrategy = 0;
    else if (strcmp(line + 13, "NEW") == 0) gCatchStrategy = 1;
    else if (strcmp(line + 13, "OLD") == 0) gCatchStrategy = 2;
    else { Serial.println("Rejected: SET STRATEGY ALL|NEW|OLD"); return; }
    gWebSettingsDirty = true;
    if (gWebRegistered) { publishWebSettings(); publishWebStatus(); }
    Serial.print("strategy=");
    Serial.println(gCatchStrategy == 1 ? "NEW" : (gCatchStrategy == 2 ? "OLD" : "ALL"));
  } else if (strcmp(line, "RESET STATS") == 0) {
    resetCatchStats();
    if (gWebRegistered) publishWebStatus();
    Serial.println("Stats reset: caught=0 fled=0 spins=0 disconnects=0");
  } else if (strcmp(line, "CLEAR PAIRING") == 0) {
    gPendingClearPairing = true;
  } else if (strcmp(line, "HELP") == 0) {
    Serial.println("Commands: STATUS, ADV ON, ADV OFF, WEB ON, WEB OFF, SET SLEEP_MINUTES n, SET STRATEGY ALL|NEW|OLD, RESET STATS, CLEAR PAIRING");
  } else if (line[0] != '\0') {
    Serial.println("Unknown command; type HELP");
  }
}

void processSerial() {
  while (Serial.available() > 0) {
    const int c = Serial.read();
    if (c < 0) break;
    if (c == '\r' || c == '\n') {
      if (gSerialLen > 0) {
        gSerialLine[gSerialLen] = '\0';
        handleSerialCommand(gSerialLine);
        gSerialLen = 0;
      }
    } else if (gSerialLen < sizeof(gSerialLine) - 1) {
      gSerialLine[gSerialLen++] = static_cast<char>(c);
    }
  }
}

}  // namespace

void ppUpgradeBootStage(const char* stage) {
  (void)stage;  // fix13: no-op
}

void ppUpgradeBegin(const PpUpgradeCallbacks& callbacks) {
  gCallbacks = callbacks;
  gBootAt = millis();
  gBegun = true;
}

void ppUpgradeReloadPersistent() {
  // fix13: no-op. Sleep dedupe loads on the first disconnected loop
  // tick instead of during boot; no settings/stats files are read.
}

void ppUpgradeRecordAdvertising(bool enabled) {
  if (enabled) {
    gAdvDeadlineAt = millis() + 120UL * 1000UL;
    gAdvDeadlineArmed = true;
  } else {
    gAdvDeadlineArmed = false;
  }
}

void ppUpgradeRecordPairingReset() {
  // Dedupe record is preserved across pairing reset by design.
}

void ppUpgradeSetupServices() {
  // fix20: register web GATT at boot for stable iOS GATT cache.
  // Writes remain rejected until Serial WEB ON sets gWebEnabled.
  if (registerWebService()) {
    Serial.println("Web GATT registered at boot; writes gated by WEB ON");
  } else {
    Serial.println("Web GATT boot registration failed; WEB ON will retry");
  }
}

void ppUpgradeLoop() {
  if (!gBegun) return;
  const bool connected = gCallbacks.connected && gCallbacks.connected();
  if (connected) {
    updateLed();  // LED off during game or web session
    if (gWebSessionActive) {
      // Web session only: deferred actions, no game-path work.
      measureBatteryIfDue();
      saveWebSettingsIfDirty();
      if (gPendingAdv >= 0) {
        const bool on = gPendingAdv == 1;
        gPendingAdv = -1;
        if (gCallbacks.setAdvertising) {
          gCallbacks.setAdvertising(on, "web");
        }
      }
      if (gPendingResetStats) {
        gPendingResetStats = false;
        resetCatchStats();
        Serial.println("Stats reset via web");
        publishWebStatus();
      }
      if (gPendingClearPairing) {
        gPendingClearPairing = false;
        gPairingResetRequested = true;
        if (gCallbacks.resetPairing) gCallbacks.resetPairing("web");
        publishWebStatus();
      }
      if (millis() - gLastStatusNotifyAt >= 1000) {
        gLastStatusNotifyAt = millis();
        publishWebStatus();
      }
    }
    return;
  }
  if (!gLoopAnnounced) {
    gLoopAnnounced = true;
    Serial.println("PGP boot stage: loop running; type STATUS");
    loadSleepDedupeOnce();
    loadWebSettingsOnce();
  }
  saveSleepDedupeIfDirty();
  saveWebSettingsIfDirty();
  if (gWebAdvRestorePending) {
    // Web page disconnected: put the exact game adv packet back so
    // Pokemon GO can find the board again without a reboot.
    gWebEnabled = false;
    restoreGameAdvertising("web-disconnect");
    gSeqPhase = 3;
    Serial.println("Web Bluetooth session done; advertising off until next RES");
  }
  if (gPendingClearPairing) {
    gPendingClearPairing = false;
    gPairingResetRequested = true;
    if (gCallbacks.resetPairing) gCallbacks.resetPairing("serial");
  }
  // fix21 RES sequence (no computer needed): boot game adv 120 s;
  // no connection -> web adv 120 s; then all off until next RES.
  {
    const bool advNow = gCallbacks.advertisingEnabled &&
                        gCallbacks.advertisingEnabled();
    if (gSeqPhase == 0 && advNow && !gWebAdvActive &&
        millis() - gBootAt < 15000) {
      gSeqPhase = 1;
      gSeqDeadlineAt = millis() + 120UL * 1000UL;
      Serial.println("RES sequence: game advertising 120 s");
    } else if (gSeqPhase == 1 && !advNow) {
      // Game window expired with no connection: switch to web.
      if (startWebWindow("res-web")) {
        gSeqPhase = 2;
        gSeqDeadlineAt = millis() + 120UL * 1000UL;
        Serial.println("RES sequence: web advertising 120 s");
      } else {
        gSeqPhase = 3;
        Serial.println("RES sequence: web start failed; all off");
      }
    } else if (gSeqPhase == 2 && (!advNow || millis() >= gSeqDeadlineAt)) {
      gWebEnabled = false;
      restoreGameAdvertising("res-web-done");
      if (gCallbacks.setAdvertising) gCallbacks.setAdvertising(false, "res-done");
      gSeqPhase = 3;
      Serial.println("RES sequence: all advertising off until next RES");
    }
  }
  processSerial();
  if (!gWebAdvActive) measureBatteryIfDue();  // fix17: keep ADC out of web adv
  if (gPendingOutcomeKind != 0 && millis() - gPendingOutcomeAt > 60000) {
    gPendingOutcomeKind = 0;  // stale outcome, do not count
  }
  updateLed();
  const bool advertising =
      gCallbacks.advertisingEnabled && gCallbacks.advertisingEnabled();
  if (!advertising && millis() - gLedForceOffAt >= 500) {
    // Deep-sleep entry point is outside this module; keep forcing the
    // LED off while adv is off so it cannot stay lit into System OFF.
    gLedForceOffAt = millis();
    setRgb(false, false, false);
  }
}

void ppUpgradeOnConnect() {
  gStatConnections++;
  gPairingResetRequested = false;
  if (gWebAdvActive || gWebEnabled) {
    // fix21: page may only read; mark now so disconnect preserves
    // pairing instead of resetting to virgin.
    markWebSession();
  } else {
    gWebSessionActive = false;
    gSeqPhase = 3;  // game connected: no web window this boot
  }
}

void ppUpgradeOnDisconnect(uint8_t reason, bool authenticated) {
  (void)reason;
  (void)authenticated;
  gStatDisconnects++;
  gPendingOutcomeKind = 0;
  if (gWebSessionActive) {
    gWebSessionEnded = true;
    if (gWebAdvActive) gWebAdvRestorePending = true;
  }
  gWebSessionActive = false;
}

bool ppUpgradeConsumeWebSession() {
  // Called from the lifecycle disconnect tail BEFORE
  // ppUpgradeOnDisconnect, so check the still-active flag too.
  const bool wasWeb = gWebSessionActive || gWebSessionEnded;
  gWebSessionActive = false;
  gWebSessionEnded = false;
  return wasWeb;
}

bool ppUpgradePairingResetRequested() {
  return gPairingResetRequested;
}

const PpUpgradeSettings& ppUpgradeSettings() {
  static const PpUpgradeSettings kSettings = {
      true, true, false, true, true,
      0, 0, 3400, 0, PP_IDENTITY_SLOT,
      0, kSleepEndMinuteTaipei, kSleepActualDefaultMinutes, 18, true, true};
  return kSettings;
}

bool ppUpgradeSleepDataEnabled() {
  return true;
}

uint16_t ppUpgradeSleepActualDurationMinutes() {
  return gSleepActualMinutes;
}

uint16_t ppUpgradeSleepWindowMinutes() {
  return sleepWindowMinutes();
}

uint16_t ppUpgradeSleepEndMinuteTaipei() {
  return kSleepEndMinuteTaipei;
}

uint16_t ppUpgradeSleepStartMinuteTaipei() {
  return sleepStartMinuteTaipei();
}

uint32_t ppUpgradeSleepSessionEndForAnchor(uint32_t anchor) {
  if (anchor < 24UL * 60UL * 60UL) return 0;
  constexpr uint32_t kTaipeiOffsetSeconds = 8UL * 60UL * 60UL;
  constexpr uint32_t kDaySeconds = 24UL * 60UL * 60UL;
  constexpr uint32_t kSevenAmSeconds = 7UL * 60UL * 60UL;
  const uint32_t localAnchor = anchor + kTaipeiOffsetSeconds;
  const uint32_t localDayStart = localAnchor - (localAnchor % kDaySeconds);
  const uint32_t localSecondsOfDay = localAnchor - localDayStart;
  if (localSecondsOfDay < kSevenAmSeconds) return anchor;
  return localDayStart + kSevenAmSeconds - kTaipeiOffsetSeconds;
}

bool ppUpgradeSleepSessionAlreadyGenerated(uint32_t sessionEnd) {
  // RAM only; no file IO in the sleep-policy / reconnect path.
  if (sessionEnd == 0) return false;
  return gLastSleepSessionDateKey != 0 &&
         gLastSleepSessionDateKey == sleepSessionDateKey(sessionEnd);
}

void ppUpgradeRecordSleepSessionGenerated(uint32_t sessionEnd) {
  if (sessionEnd == 0) return;
  gLastSleepSessionEnd = sessionEnd;
  gLastSleepSessionDateKey = sleepSessionDateKey(sessionEnd);
  gSleepDedupeDirty = true;  // written on a disconnected loop tick
}

void ppUpgradeRecordSleepDuplicateSuppressed(uint32_t sessionEnd) {
  (void)sessionEnd;
  gSuppressedSleepDuplicates++;
  gSleepDedupeDirty = true;
  Serial.print("Duplicate mock sleep session suppressed; lastSleepSessionEnd=0x");
  Serial.println(gLastSleepSessionEnd, HEX);
}

uint32_t ppUpgradeLastSleepSessionEnd() {
  return gLastSleepSessionEnd;
}

uint16_t ppUpgradeAdvertisingIntervalUnits() {
  return 160;  // original 100 ms; not used since fix9
}

void ppUpgradeApplyConnectionPreferences() {
  // No-op: original GAP preferences stand exactly as in advtoggle6.
}

PpUpgradePromptKind ppUpgradeClassifyLedPayload(const uint8_t* data,
                                                uint16_t len) {
  // Exact advtoggle6 mapping; button runtime no longer calls this in
  // fix10 (original inline handling restored), kept for API parity.
  if (data == nullptr || len < 7 || data[0] != 0 || data[1] != 0 ||
      data[2] != 0) {
    return PP_UPGRADE_PROMPT_NONE;
  }
  if (data[3] == 0x01 && len == 7 && data[4] == 0x0a && data[5] == 0 &&
      data[6] == 0) {
    return PP_UPGRADE_PROMPT_ACK;
  }
  if (data[3] == 0x1b) return PP_UPGRADE_PROMPT_POKESTOP;
  if (data[3] == 0x0f) return PP_UPGRADE_PROMPT_POKEMON_REGISTERED;
  return PP_UPGRADE_PROMPT_NONE;
}

void ppUpgradeRecordPrompt(PpUpgradePromptKind kind, bool willPress) {
  (void)kind;
  (void)willPress;  // skipped prompts are not counted as outcomes
}

void ppUpgradeRecordButtonPress(PpUpgradePromptKind kind) {
  if (kind == PP_UPGRADE_PROMPT_POKESTOP) {
    gStatSpins++;
    gPendingOutcomeKind = 0;
  } else if (kind == PP_UPGRADE_PROMPT_POKEMON_NEW ||
             kind == PP_UPGRADE_PROMPT_POKEMON_REGISTERED) {
    gPendingOutcomeKind = static_cast<uint8_t>(kind);
    gPendingOutcomeAt = millis();
  }
}

void ppUpgradeRecordAck(bool timeout) {
  // Inferred outcome (not server-confirmed): ack after a Pokemon
  // press counts as caught, ack timeout counts as fled.
  if (gPendingOutcomeKind == PP_UPGRADE_PROMPT_POKEMON_NEW ||
      gPendingOutcomeKind == PP_UPGRADE_PROMPT_POKEMON_REGISTERED) {
    if (timeout) gStatFled++;
    else gStatCaught++;
  }
  gPendingOutcomeKind = 0;
}

uint8_t ppUpgradeCatchStrategy() {
  return gCatchStrategy;
}

bool ppUpgradeShouldPressPokemon() {
  // Current button runtime only identifies the registered prompt
  // (0x0f); NEW therefore skips it. A distinct new-Pokemon payload
  // is not yet confirmed, so NEW cannot press new prompts yet.
  return gCatchStrategy != 1;
}

void ppUpgradeRecordError(uint8_t code) {
  (void)code;
}

uint32_t ppUpgradePressDelayMs() {
  return 0;
}

uint16_t ppUpgradeBatteryMilliVolts() {
  return gBatteryMv;
}

bool ppUpgradeLowBattery() {
  return false;
}
