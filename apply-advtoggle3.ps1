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

Replace-Exact 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle2' 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle3'

Replace-Exact 'static uint32_t advertisingStatusPrintAt = 0;' @'
static uint32_t advertisingStatusPrintAt = 0;
struct RetainedAdvertisingToggle {
  uint32_t magic;
  uint32_t enabled;
  uint32_t inverse;
};
static RetainedAdvertisingToggle retainedAdvertisingToggle
    __attribute__((section(".noinit.advtoggle"), used));
static constexpr uint32_t RETAINED_ADVERTISING_MAGIC = 0x41445654UL;
'@.TrimEnd()

$OldInit = @'
  bool storedEnabled = loadAdvertisingToggleState();
  bool pinReset = (bootResetReason & POWER_RESETREAS_RESETPIN_Msk) != 0;
  bool offWake = (bootResetReason & POWER_RESETREAS_OFF_Msk) != 0;
  advertisingEnabled = (pinReset || offWake) ? !storedEnabled : false;
  saveAdvertisingToggleState();
'@.TrimEnd()

$NewInit = @'
  bool storedEnabled = loadAdvertisingToggleState();
  bool retainedValid =
      retainedAdvertisingToggle.magic == RETAINED_ADVERTISING_MAGIC &&
      retainedAdvertisingToggle.inverse == ~retainedAdvertisingToggle.enabled &&
      retainedAdvertisingToggle.enabled <= 1;
  // The bootloader clears RESETREAS, so a valid retained-RAM marker is
  // used to distinguish a RES reboot from a true power-on.
  advertisingEnabled = retainedValid ? (retainedAdvertisingToggle.enabled == 0) : false;
  retainedAdvertisingToggle.magic = RETAINED_ADVERTISING_MAGIC;
  retainedAdvertisingToggle.enabled = advertisingEnabled ? 1 : 0;
  retainedAdvertisingToggle.inverse = ~retainedAdvertisingToggle.enabled;
  saveAdvertisingToggleState();
'@.TrimEnd()

Replace-Exact $OldInit $NewInit

$OldSave = @'
static void saveAdvertisingToggleState()
{
  InternalFS.remove(ADVERTISING_TOGGLE_STATE_PATH);
'@.TrimEnd()

$NewSave = @'
static void saveAdvertisingToggleState()
{
  retainedAdvertisingToggle.magic = RETAINED_ADVERTISING_MAGIC;
  retainedAdvertisingToggle.enabled = advertisingEnabled ? 1 : 0;
  retainedAdvertisingToggle.inverse = ~retainedAdvertisingToggle.enabled;
  InternalFS.remove(ADVERTISING_TOGGLE_STATE_PATH);
'@.TrimEnd()

Replace-Exact $OldSave $NewSave

$Backup = "${Path}.bak-advtoggle3"
if (-not (Test-Path -LiteralPath $Backup)) {
    Copy-Item -LiteralPath $Path -Destination $Backup
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
Write-Host 'advtoggle3 retained-RAM toggle applied successfully.'
Write-Host 'Upload, open Serial Monitor 115200, wait for OFF status, then press RES once.'
