$ErrorActionPreference = 'Stop'

$ChineseFolder = -join ([char[]](0x539F, 0x59CB, 0x6A94, 0x6848))
$Root = Join-Path 'C:\Users\Dennis\Downloads\XA' $ChineseFolder
$Root = Join-Path $Root 'OK\pgpemu_nrf52_plusplus_exp'
$InoPath = Join-Path $Root 'pgpemu_nrf52_plusplus_exp.ino'
$SleepPath = Join-Path $Root 'pp_sleep_export.cpp'
foreach ($Path in @($InoPath, $SleepPath)) {
    if (-not (Test-Path -LiteralPath $Path)) { throw "File not found: $Path" }
}

$script:InoContent = [System.IO.File]::ReadAllText($InoPath).Replace("`r`n", "`n")
$script:SleepContent = [System.IO.File]::ReadAllText($SleepPath).Replace("`r`n", "`n")

function Replace-Ino {
    param([string]$OldText, [string]$NewText)
    $OldText = $OldText.Replace("`r`n", "`n")
    $NewText = $NewText.Replace("`r`n", "`n")
    $Count = ([regex]::Matches($script:InoContent, [regex]::Escape($OldText))).Count
    if ($Count -ne 1) { throw "INO expected 1 match but found $Count for: $OldText" }
    $script:InoContent = $script:InoContent.Replace($OldText, $NewText)
}

function Replace-Sleep {
    param([string]$OldText, [string]$NewText)
    $OldText = $OldText.Replace("`r`n", "`n")
    $NewText = $NewText.Replace("`r`n", "`n")
    $Count = ([regex]::Matches($script:SleepContent, [regex]::Escape($OldText))).Count
    if ($Count -ne 1) { throw "SLEEP expected 1 match but found $Count for: $OldText" }
    $script:SleepContent = $script:SleepContent.Replace($OldText, $NewText)
}

Replace-Ino 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle5-nored' 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle6-nored-sleepnight'

$OldTimeout = @'
  if (!advertisingEnabled || !advertisingTimeoutArmed ||
      activeConnHandle != BLE_CONN_HANDLE_INVALID) {
    return;
  }
'@.TrimEnd()

$NewTimeout = @'
  if (!advertisingEnabled || !advertisingTimeoutArmed) {
    return;
  }
  if (activeConnHandle != BLE_CONN_HANDLE_INVALID) {
    // A connection pauses the no-connection countdown. After a normal
    // disconnect, advertising gets a fresh full 60-second window.
    advertisingTimeoutAt = millis() + ADVERTISING_NO_CONNECT_TIMEOUT_MS;
    return;
  }
'@.TrimEnd()

Replace-Ino $OldTimeout $NewTimeout

$OldPrepare = @'
static void prepareReconnectSleepStateForAnchor(uint32_t anchor)
{
  clearSleepStreamStage();
  gMockSleepState = kDefaultMockSleepState;
  gMockSleepState.runtimeAnchor = anchor;
'@.TrimEnd()

$NewPrepare = @'
static uint32_t sleepSessionEndForAnchorTaipei(uint32_t anchor)
{
  // The mock session is 496 minutes. End it at 07:00 Taipei time so it
  // belongs to the previous night and is ready before an 08:00 reward
  // reset. Before 07:00, end it at the reconnect time instead.
  constexpr uint32_t kTaipeiOffsetSeconds = 8UL * 60UL * 60UL;
  constexpr uint32_t kDaySeconds = 24UL * 60UL * 60UL;
  constexpr uint32_t kSevenAmSeconds = 7UL * 60UL * 60UL;
  const uint32_t localAnchor = anchor + kTaipeiOffsetSeconds;
  const uint32_t localDayStart = localAnchor - (localAnchor % kDaySeconds);
  const uint32_t localSecondsOfDay = localAnchor - localDayStart;
  if (localSecondsOfDay < kSevenAmSeconds) {
    return anchor;
  }
  return localDayStart + kSevenAmSeconds - kTaipeiOffsetSeconds;
}

static void prepareReconnectSleepStateForAnchor(uint32_t anchor)
{
  clearSleepStreamStage();
  gMockSleepState = kDefaultMockSleepState;
  gMockSleepState.runtimeAnchor = sleepSessionEndForAnchorTaipei(anchor);
  Serial.print("Mock sleep session end anchor 0x");
  Serial.println(gMockSleepState.runtimeAnchor, HEX);
'@.TrimEnd()

Replace-Sleep $OldPrepare $NewPrepare

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Item in @(
    @{ Path = $InoPath; Content = $script:InoContent },
    @{ Path = $SleepPath; Content = $script:SleepContent }
)) {
    $Backup = "$($Item.Path).bak-sleepnight-advfix"
    if (-not (Test-Path -LiteralPath $Backup)) {
        Copy-Item -LiteralPath $Item.Path -Destination $Backup
    }
    [System.IO.File]::WriteAllText($Item.Path, $Item.Content, $Utf8NoBom)
}

Write-Host 'sleepnight + advertising timer fix applied successfully.'
Write-Host 'Build tag must end with -advtoggle6-nored-sleepnight.'
Write-Host 'Upload with Seeed XIAO nRF52840 + S140 7.3.0.'
