#pragma once

#include <stdint.h>

struct PpUpgradeSettings {
  bool catchNew;
  bool catchRegistered;
  bool randomDelay;
  bool sleepDataEnabled;
  bool ledEnabled;
  uint16_t pressDelayMs;
  uint16_t randomDelayMaxMs;
  uint16_t lowBatteryMv;
  uint8_t powerProfile;       // 0 balanced, 1 low power, 2 performance
  uint8_t identitySlotDesired;
  // Future placeholders: persisted and exposed, deliberately not applied yet.
  int8_t futureTxPowerDbm;
  uint16_t futureSleepEndMinute;
  // Desired Pokemon GO actual credited sleep, not total session window.
  // Default 430 minutes (7h10). Session end remains 07:00 Taipei; the
  // start/window are derived in pp_plusplus_upgrade.cpp.
  uint16_t sleepActualDurationMinutes;
  uint8_t futureSleepIntervalHours;
  bool futureAutoCatch;
  bool futureAutoSpin;
};

struct PpUpgradeCallbacks {
  bool (*advertisingEnabled)();
  bool (*connected)();
  uint8_t (*pairingStage)();
  void (*setAdvertising)(bool enabled, const char* reason);
  void (*resetPairing)(const char* reason);
  const char* buildTag;
};

enum PpUpgradePromptKind : uint8_t {
  PP_UPGRADE_PROMPT_NONE = 0,
  PP_UPGRADE_PROMPT_POKEMON_NEW = 1,
  PP_UPGRADE_PROMPT_POKEMON_REGISTERED = 2,
  PP_UPGRADE_PROMPT_POKESTOP = 3,
  PP_UPGRADE_PROMPT_ACK = 4,
};

void ppUpgradeBegin(const PpUpgradeCallbacks& callbacks);
void ppUpgradeBootStage(const char* stage);
void ppUpgradeReloadPersistent();
void ppUpgradeRecordAdvertising(bool enabled);
void ppUpgradeRecordPairingReset();
void ppUpgradeSetupServices();
void ppUpgradeLoop();
void ppUpgradeOnConnect();
void ppUpgradeOnDisconnect(uint8_t reason, bool authenticated);
bool ppUpgradeConsumeWebSession();
bool ppUpgradePairingResetRequested();
const PpUpgradeSettings& ppUpgradeSettings();
bool ppUpgradeSleepDataEnabled();
uint16_t ppUpgradeSleepActualDurationMinutes();
uint16_t ppUpgradeSleepWindowMinutes();
uint16_t ppUpgradeSleepStartMinuteTaipei();
uint16_t ppUpgradeSleepEndMinuteTaipei();
uint32_t ppUpgradeSleepSessionEndForAnchor(uint32_t anchor);
bool ppUpgradeSleepSessionAlreadyGenerated(uint32_t sessionEnd);
void ppUpgradeRecordSleepSessionGenerated(uint32_t sessionEnd);
void ppUpgradeRecordSleepDuplicateSuppressed(uint32_t sessionEnd);
uint32_t ppUpgradeLastSleepSessionEnd();
uint16_t ppUpgradeAdvertisingIntervalUnits();
void ppUpgradeApplyConnectionPreferences();
PpUpgradePromptKind ppUpgradeClassifyLedPayload(const uint8_t* data, uint16_t len);
void ppUpgradeRecordPrompt(PpUpgradePromptKind kind, bool willPress);
void ppUpgradeRecordButtonPress(PpUpgradePromptKind kind);
void ppUpgradeRecordAck(bool timeout);
void ppUpgradeRecordError(uint8_t code);
uint32_t ppUpgradePressDelayMs();
uint16_t ppUpgradeBatteryMilliVolts();
uint8_t ppUpgradeCatchStrategy();  // 0=ALL 1=NEW 2=OLD
bool ppUpgradeShouldPressPokemon();
bool ppUpgradeLowBattery();
