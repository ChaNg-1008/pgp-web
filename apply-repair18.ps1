$ErrorActionPreference = 'Stop'

# Build the Chinese folder name from Unicode code points so this script
# remains pure ASCII and Windows PowerShell 5.1 parses it correctly.
$ChineseFolder = -join ([char[]](0x539F, 0x59CB, 0x6A94, 0x6848))
$Root = Join-Path 'C:\Users\Dennis\Downloads\XA' $ChineseFolder
$Root = Join-Path $Root 'OK\pgpemu_nrf52_plusplus_exp'

function Replace-Exact {
    param(
        [Parameter(Mandatory = $true)][string]$FileName,
        [Parameter(Mandatory = $true)][string]$OldText,
        [Parameter(Mandatory = $true)][string]$NewText
    )

    $Path = Join-Path $Root $FileName
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "File not found: $Path"
    }

    $Content = [System.IO.File]::ReadAllText($Path).Replace("`r`n", "`n")
    $OldText = $OldText.Replace("`r`n", "`n")
    $NewText = $NewText.Replace("`r`n", "`n")
    $Count = ([regex]::Matches($Content, [regex]::Escape($OldText))).Count
    if ($Count -ne 1) {
        throw "$FileName expected 1 match but found $Count. This file was not changed."
    }

    $Backup = "${Path}.bak-repair18"
    if (-not (Test-Path -LiteralPath $Backup)) {
        Copy-Item -LiteralPath $Path -Destination $Backup
    }

    $Updated = $Content.Replace($OldText, $NewText)
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Updated, $Utf8NoBom)
    Write-Host "Modified: $FileName"
}

Replace-Exact 'pgpemu_nrf52_plusplus_exp.ino' `
    'donor-serviceflow-v190-serviceb-parity-0517' `
    'donor-serviceflow-v190-serviceb-parity-0517-repair18'

Replace-Exact 'pp_app_lifecycle.cpp' `
    "  ppClearReconnectSleepPolicyState();`n  refs.resetUnpairedState();" `
    "  ppClearReconnectSleepPolicyState();`n  Bluefruit.Periph.clearBonds();`n  refs.resetUnpairedState();"

Replace-Exact 'pp_auth_protocol.h' `
    'bool ppAuthProtocolIsFirstPairControlWrite(const uint8_t* data, uint16_t len);' `
    "bool ppAuthProtocolIsFirstPairControlWrite(const uint8_t* data, uint16_t len);`nbool ppAuthProtocolIsFreshPair18Write(const uint8_t* data, uint16_t len);"

$FreshPairFunction = @'
bool ppAuthProtocolIsFreshPair18Write(const uint8_t* data, uint16_t len)
{
  return data != nullptr && len == 6 && data[0] == 0x18;
}

bool ppAuthProtocolIsFirstPairControlWrite(const uint8_t* data, uint16_t len)
'@

Replace-Exact 'pp_auth_protocol.cpp' `
    'bool ppAuthProtocolIsFirstPairControlWrite(const uint8_t* data, uint16_t len)' `
    $FreshPairFunction.TrimEnd()

$CoordinatorBlock = @'
  if ((*refs.pairingStage == PAIR_STAGE_AUTHENTICATED || *refs.persistentReconnectReady) &&
      ppAuthProtocolIsFreshPair18Write(data, len)) {
    Serial.println("Authenticated state received fresh-pair 0x18 -> resetting pairing for re-pair");
    refs.resetPairingFromApp("authenticated fresh-pair 0x18");
    return CONNECTION_COORDINATOR_AUTH_HANDLED_NO_STORE;
  }

  if (ppAuthProtocolIsFirstPairControlWrite(data, len)) {
'@

Replace-Exact 'pp_connection_coordinator.cpp' `
    '  if (ppAuthProtocolIsFirstPairControlWrite(data, len)) {' `
    $CoordinatorBlock.TrimEnd()

Write-Host ''
Write-Host 'repair18 applied successfully. Backups use suffix .bak-repair18'
Write-Host 'Open pgpemu_nrf52_plusplus_exp.ino in Arduino IDE, select Seeed XIAO nRF52840 + S140 7.3.0, then upload.'
