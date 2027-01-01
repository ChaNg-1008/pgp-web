# Incremental fix13 -> fix14 (short tag pgp-adv7-s430-fix14).
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix14; never touches
# pp_device_material.h. No files written on any mismatch.
# fix13 on-device: game reconnect/sleep fine, but iOS Bluefy web
# page connect button did nothing. Page filters requestDevice by
# services:[web UUID] yet firmware never advertised that UUID, so
# no device matched the picker. fix14: while WEB ON (game
# disconnected), advertising packet is swapped to flags + web
# service UUID (21/31 bytes), scan response = device name.
# Original game adv/scan-response bytes are saved and restored on
# WEB OFF and automatically after a web session disconnects, so
# game advertising is byte-identical when web is off. Each web use
# needs a fresh Serial WEB ON. Everything else = fix13.
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  SleepPolicy = Join-Path $SketchDir 'pp_sleep_policy.cpp'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
foreach ($f in @($Files.Values) + @($SrcCpp)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix14')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix14')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix13: Web Bluetooth re-added on verified fix12')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix13. No files written.'
}
if ($SketchCpp.Contains('fix14: advertise web service UUID')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix14. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix14: advertise web service UUID while WEB ON',
                      'startWebAdvertising',
                      'restoreGameAdvertising',
                      'Bluefruit.Advertising.addService(gWebService)')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix14 (missing: $Marker). No files written."
  }
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix13')) {
  throw 'Sketch .ino is not fix13 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix13' 'pgp-adv7-s430-fix14'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix14, RAM-only dedupe).')
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix14')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix14 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix14. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix14, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'STATUS must show web=off pairingStage=3 sleepActualTargetMin=430.'
Write-Host 'Web test: game disconnected, Serial WEB ON (expect Web adv lines),'
Write-Host 'within 120 s open web-bluetooth.html in Bluefy/Chrome, connect, save, disconnect.'
Write-Host 'After web disconnect game advertising auto-restores; reconnect Pokemon GO: must NOT ask to initialize.'
