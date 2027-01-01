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

Replace-Exact 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle3' 'donor-serviceflow-v190-serviceb-parity-0517-repair18-advtoggle4'

$OldInit = @'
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

$NewInit = @'
  bool storedEnabled = loadAdvertisingToggleState();
  // RESETREAS and retained RAM are cleared by this bootloader/startup,
  // so every reboot toggles the persisted advertising state. The 60s
  // no-connection timeout returns it to OFF automatically.
  advertisingEnabled = !storedEnabled;
  saveAdvertisingToggleState();
'@.TrimEnd()

Replace-Exact $OldInit $NewInit

$Backup = "${Path}.bak-advtoggle4"
if (-not (Test-Path -LiteralPath $Backup)) {
    Copy-Item -LiteralPath $Path -Destination $Backup
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
Write-Host 'advtoggle4 every-reboot toggle applied successfully.'
Write-Host 'Upload, open Serial Monitor 115200, then press RES once to toggle.'
