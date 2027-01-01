$ErrorActionPreference = 'Stop'

$ChineseFolder = -join ([char[]](0x539F, 0x59CB, 0x6A94, 0x6848))
$Root = Join-Path 'C:\Users\Dennis\Downloads\XA' $ChineseFolder
$Root = Join-Path $Root 'OK\pgpemu_nrf52_plusplus_exp'
$Path = Join-Path $Root 'pgpemu_nrf52_plusplus_exp.ino'

if (-not (Test-Path -LiteralPath $Path)) {
    throw "File not found: $Path"
}

$Content = [System.IO.File]::ReadAllText($Path).Replace("`r`n", "`n")

function Replace-Exact {
    param([string]$OldText, [string]$NewText)
    $OldText = $OldText.Replace("`r`n", "`n")
    $NewText = $NewText.Replace("`r`n", "`n")
    $Count = ([regex]::Matches($script:Content, [regex]::Escape($OldText))).Count
    if ($Count -ne 1) {
        throw "Expected 1 match but found $Count for: $OldText"
    }
    $script:Content = $script:Content.Replace($OldText, $NewText)
}

Replace-Exact 'donor-serviceflow-v190-serviceb-parity-0517-repair18' 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle'

Replace-Exact 'static constexpr uint32_t DISCONNECTED_SLEEP_TIMEOUT_MS = 15UL * 60UL * 1000UL;' @'
static constexpr uint32_t DISCONNECTED_SLEEP_TIMEOUT_MS = 15UL * 60UL * 1000UL;
static constexpr uint32_t ADVERTISING_NO_CONNECT_TIMEOUT_MS = 60UL * 1000UL;
static constexpr char ADVERTISING_TOGGLE_STATE_PATH[] = "/adv_toggle.bin";
'@.TrimEnd()

Replace-Exact 'static uint16_t activeConnHandle = BLE_CONN_HANDLE_INVALID;' @'
static uint16_t activeConnHandle = BLE_CONN_HANDLE_INVALID;
static uint32_t bootResetReason = 0;
static bool advertisingToggleInitialized = false;
static bool advertisingEnabled = false;
static bool advertisingTimeoutArmed = false;
static uint32_t advertisingTimeoutAt = 0;
'@.TrimEnd()

$OldStart = @'
static void start_advertising()
{
  ppStartAdvertising(makeBleAdvertisingConfig());
}
'@.TrimEnd()

$NewStart = @'
static bool loadAdvertisingToggleState()
{
  File file(InternalFS);
  if (!file.open(ADVERTISING_TOGGLE_STATE_PATH, FILE_O_READ)) {
    return false;
  }
  uint8_t value = 0;
  int readLen = file.read(&value, sizeof(value));
  file.close();
  return readLen == static_cast<int>(sizeof(value)) && value == 1;
}

static void saveAdvertisingToggleState()
{
  InternalFS.remove(ADVERTISING_TOGGLE_STATE_PATH);
  File file(InternalFS);
  if (!file.open(ADVERTISING_TOGGLE_STATE_PATH, FILE_O_WRITE)) {
    Serial.println("Advertising toggle state save failed");
    return;
  }
  uint8_t value = advertisingEnabled ? 1 : 0;
  file.write(&value, sizeof(value));
  file.close();
}

static void initializeAdvertisingToggle()
{
  if (advertisingToggleInitialized) {
    return;
  }
  advertisingToggleInitialized = true;

  bool storedEnabled = loadAdvertisingToggleState();
  bool pinReset = (bootResetReason & POWER_RESETREAS_RESETPIN_Msk) != 0;
  bool offWake = (bootResetReason & POWER_RESETREAS_OFF_Msk) != 0;
  advertisingEnabled = (pinReset || offWake) ? !storedEnabled : false;
  saveAdvertisingToggleState();

  Serial.print("Advertising toggle boot reset_reason=0x");
  Serial.print(bootResetReason, HEX);
  Serial.print(" stored=");
  Serial.print(storedEnabled ? "on" : "off");
  Serial.print(" now=");
  Serial.println(advertisingEnabled ? "on" : "off");
}

static void start_advertising()
{
  initializeAdvertisingToggle();
  if (!advertisingEnabled) {
    advertisingTimeoutArmed = false;
    Bluefruit.Advertising.restartOnDisconnect(false);
    Bluefruit.Advertising.stop();
    Serial.println("Bluetooth advertising OFF (press RES once to turn on)");
    return;
  }

  ppStartAdvertising(makeBleAdvertisingConfig());
  if (activeConnHandle == BLE_CONN_HANDLE_INVALID) {
    advertisingTimeoutArmed = true;
    advertisingTimeoutAt = millis() + ADVERTISING_NO_CONNECT_TIMEOUT_MS;
    Serial.println("Bluetooth advertising ON for 60 seconds");
  }
}

static void processAdvertisingTimeout()
{
  if (!advertisingEnabled || !advertisingTimeoutArmed ||
      activeConnHandle != BLE_CONN_HANDLE_INVALID) {
    return;
  }
  if (static_cast<int32_t>(millis() - advertisingTimeoutAt) < 0) {
    return;
  }

  advertisingEnabled = false;
  advertisingTimeoutArmed = false;
  saveAdvertisingToggleState();
  Bluefruit.Advertising.restartOnDisconnect(false);
  Bluefruit.Advertising.stop();
  Serial.println("Bluetooth advertising OFF after 60 seconds without connection");
}
'@.TrimEnd()

Replace-Exact $OldStart $NewStart

$OldSetup = @'
void setup()
{
  ppRunBootSequence(makeAppBootRefs());
}
'@.TrimEnd()

$NewSetup = @'
void setup()
{
  bootResetReason = NRF_POWER->RESETREAS;
  NRF_POWER->RESETREAS = bootResetReason;
  ppRunBootSequence(makeAppBootRefs());
}
'@.TrimEnd()

Replace-Exact $OldSetup $NewSetup

$OldLoop = @'
void loop()
{
  ppRunMainLoopTick(makeAppLoopRefs());
}
'@.TrimEnd()

$NewLoop = @'
void loop()
{
  ppRunMainLoopTick(makeAppLoopRefs());
  processAdvertisingTimeout();
}
'@.TrimEnd()

Replace-Exact $OldLoop $NewLoop

$Backup = "${Path}.bak-advtoggle"
if (-not (Test-Path -LiteralPath $Backup)) {
    Copy-Item -LiteralPath $Path -Destination $Backup
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)

Write-Host 'advtoggle applied successfully. Backup suffix: .bak-advtoggle'
Write-Host 'Upload with Seeed XIAO nRF52840 + S140 7.3.0. Build tag must end with -advtoggle.'
