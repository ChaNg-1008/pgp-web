# Incremental fix19 -> fix20 (short tag pgp-adv7-s430-fix20).
# Exact-match only; backs up .bak-fix20; never touches
# pp_device_material.h. No files written on any mismatch.
# iOS Bluetooth Browser connected under fix19 but reported
# unknown service 9d3f0001. Web GATT was registered only after
# Serial WEB ON, so iOS cached the earlier game-only topology
# and did not rediscover. fix20 registers web GATT at boot;
# writes stay gated until WEB ON. First iOS connect may need
# forget-device/Bluetooth toggle once to clear old cache.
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
  if (Test-Path -LiteralPath ($f + '.bak-fix20')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix20')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix19: direct SoftDevice web advertising')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix19. No files written.'
}
if ($SketchCpp.Contains('fix20: register web GATT service at boot')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix20. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix20: register web GATT service at boot',
                      'Web GATT registered at boot; writes gated by WEB ON',
                      'sd_ble_gap_adv_set_configure')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix20 (missing: $Marker). No files written."
  }
}
if ($PackagedCpp.Contains('kWebAdvData')) {
  throw 'Packaged pp_plusplus_upgrade.cpp still has hand-built adv packet. No files written.'
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix19')) {
  throw 'Sketch .ino is not fix19 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix19' 'pgp-adv7-s430-fix20'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix20, RAM-only dedupe).')
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix20')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix20 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix20. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix20, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Boot log must show Web GATT registered at boot. STATUS web=disabled until WEB ON.'
Write-Host 'Web test: game disconnected, Serial WEB ON (expect Web adv start ok),'
Write-Host 'within 120 s open web page v12, connect iOS/Android/computer, check status/stats, disconnect.'
Write-Host 'If iOS still unknown service, forget device / toggle Bluetooth once, then retry.'
Write-Host 'After web disconnect game advertising auto-restores; reconnect Pokemon GO.'
