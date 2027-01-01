$ErrorActionPreference = 'Stop'

$ChineseFolder = -join ([char[]](0x539F, 0x59CB, 0x6A94, 0x6848))
$Root = Join-Path 'C:\Users\Dennis\Downloads\XA' $ChineseFolder
$Root = Join-Path $Root 'OK\pgpemu_nrf52_plusplus_exp'
$Path = Join-Path $Root 'pgpemu_nrf52_plusplus_exp.ino'
if (-not (Test-Path -LiteralPath $Path)) { throw "File not found: $Path" }
$Content = [System.IO.File]::ReadAllText($Path).Replace("`r`n", "`n")

function Replace-Exact {
    param([string]$OldText, [string]$NewText)
    $OldText = $OldText.Replace("`r`n", "`n")
    $NewText = $NewText.Replace("`r`n", "`n")
    $Count = ([regex]::Matches($script:Content, [regex]::Escape($OldText))).Count
    if ($Count -ne 1) { throw "Expected 1 match but found $Count for: $OldText" }
    $script:Content = $script:Content.Replace($OldText, $NewText)
}

Replace-Exact 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle' 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle2'

Replace-Exact 'static uint32_t advertisingTimeoutAt = 0;' @'
static uint32_t advertisingTimeoutAt = 0;
static uint32_t advertisingStatusPrintAt = 0;
'@.TrimEnd()

$OldProcess = @'
static void processAdvertisingTimeout()
{
  if (!advertisingEnabled || !advertisingTimeoutArmed ||
'@.TrimEnd()

$NewProcess = @'
static void processAdvertisingTimeout()
{
  if (advertisingToggleInitialized &&
      static_cast<int32_t>(millis() - advertisingStatusPrintAt) >= 0) {
    advertisingStatusPrintAt = millis() + 5000;
    pinMode(LED_BUILTIN, OUTPUT);
    digitalWrite(LED_BUILTIN, advertisingEnabled ? LOW : HIGH);
    Serial.print("Advertising status: ");
    Serial.print(advertisingEnabled ? "ON" : "OFF");
    Serial.print(" reset_reason=0x");
    Serial.print(bootResetReason, HEX);
    Serial.print(" connected=");
    Serial.println(activeConnHandle != BLE_CONN_HANDLE_INVALID ? "yes" : "no");
  }

  if (!advertisingEnabled || !advertisingTimeoutArmed ||
'@.TrimEnd()

Replace-Exact $OldProcess $NewProcess

$Backup = "${Path}.bak-advtoggle2"
if (-not (Test-Path -LiteralPath $Backup)) {
    Copy-Item -LiteralPath $Path -Destination $Backup
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
Write-Host 'advtoggle2 status applied successfully.'
Write-Host 'Upload, open Serial Monitor COM5 115200, then press RES once.'
