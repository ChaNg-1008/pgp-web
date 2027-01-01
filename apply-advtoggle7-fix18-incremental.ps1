# Incremental fix17 -> fix18 (short tag pgp-adv7-s430-fix18).
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix18; never touches
# pp_device_material.h. No files written on any mismatch.
# fix18: fix17 WEB ON packet bytes were identical to fix14, yet
# Chrome service-filter page still did not find the board (fix14
# success was an acceptAllDevices page). Suspect: advertising
# type/interval/fast-timeout inherited from the game config, or a
# silent addService/start failure (return values were ignored).
# fix18 forces connectable+scannable type, 20 ms interval for the
# whole 120 s window, checks addFlags/addService/addName/start and
# logs advBytes/scanBytes. Battery ADC paused during web adv.
# Page v11: service OR namePrefix filter, v9 text cleaned.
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
  if (Test-Path -LiteralPath ($f + '.bak-fix18')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix18')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix17: WEB ON advertising made explicit')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix17. No files written.'
}
if ($SketchCpp.Contains('fix18: WEB ON advertising start fallback')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix18. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix18: WEB ON advertising start fallback',
                      'Bluefruit.Advertising.addService(gWebService)',
                      'BLE_GAP_ADV_TYPE_CONNECTABLE_SCANNABLE_UNDIRECTED',
                      'setInterval(32, 244)')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix18 (missing: $Marker). No files written."
  }
}
if ($PackagedCpp.Contains('kWebAdvData')) {
  throw 'Packaged pp_plusplus_upgrade.cpp still has hand-built adv packet. No files written.'
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix17')) {
  throw 'Sketch .ino is not fix17 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix17' 'pgp-adv7-s430-fix18'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix18, RAM-only dedupe).')
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix18')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix18 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix18. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix18, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'STATUS must show web=off sleepActualTargetMin=430 strategy=ALL.'
Write-Host 'Web test: game disconnected, Serial WEB ON (expect Web adv: flags=ok service=ok name=ok start=ok advBytes=21 scanBytes=19),'
Write-Host 'within 120 s open web page v11 in Chrome/Bluefy, connect, check status/stats, disconnect.'
Write-Host 'If any Web adv field shows FAIL, paste that log line before retrying.'
Write-Host 'After web disconnect game advertising auto-restores; reconnect Pokemon GO.'
