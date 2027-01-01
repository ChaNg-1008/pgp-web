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

Replace-Exact 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle4' 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle5-nored'

$OldInit = @'
static void initializeAdvertisingToggle()
{
'@.TrimEnd()

$NewInit = @'
static void initializeAdvertisingToggle()
{
  Bluefruit.autoConnLed(false);
#ifdef LED_RED
  pinMode(LED_RED, OUTPUT);
  digitalWrite(LED_RED, HIGH);
#endif
#ifdef LED_GREEN
  pinMode(LED_GREEN, OUTPUT);
  digitalWrite(LED_GREEN, HIGH);
#endif
#ifdef LED_BLUE
  pinMode(LED_BLUE, OUTPUT);
  digitalWrite(LED_BLUE, HIGH);
#endif
'@.TrimEnd()

Replace-Exact $OldInit $NewInit

$OldStatus = @'
    advertisingStatusPrintAt = millis() + 5000;
    pinMode(LED_BUILTIN, OUTPUT);
'@.TrimEnd()

$NewStatus = @'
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
'@.TrimEnd()

Replace-Exact $OldStatus $NewStatus

Replace-Exact 'digitalWrite(LED_BUILTIN, advertisingEnabled ? LOW : HIGH);' 'digitalWrite(LED_BUILTIN, (advertisingEnabled && activeConnHandle == BLE_CONN_HANDLE_INVALID) ? LOW : HIGH);'

$Backup = "${Path}.bak-nored"
if (-not (Test-Path -LiteralPath $Backup)) {
    Copy-Item -LiteralPath $Path -Destination $Backup
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
Write-Host 'No-red-LED change applied successfully.'
Write-Host 'Upload the same .ino and reconnect to test.'
