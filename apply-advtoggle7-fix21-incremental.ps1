# Incremental fix20 -> fix21 (short tag pgp-adv7-s430-fix21).
# Exact-match only; backs up .bak-fix21; never touches
# pp_device_material.h. No files written on any mismatch.
# RES once: game adv 120 s, no connection -> web adv 120 s,
# then all off until next RES. Web session marked on connect
# so read-only web disconnect preserves pairing (fix20 reset
# it to virgin, forcing fresh game auth that stalled).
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
  if (Test-Path -LiteralPath ($f + '.bak-fix21')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix21')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix20: register web GATT service at boot')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix20. No files written.'
}
if ($SketchCpp.Contains('fix21: RES sequence')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix21. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix21: RES sequence',
                      'RES sequence: game advertising 120 s',
                      'sd_ble_gap_adv_set_configure')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix21 (missing: $Marker). No files written."
  }
}
if ($PackagedCpp.Contains('kWebAdvData')) {
  throw 'Packaged pp_plusplus_upgrade.cpp still has hand-built adv packet. No files written.'
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix20')) {
  throw 'Sketch .ino is not fix20 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix20' 'pgp-adv7-s430-fix21'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix21, RAM-only dedupe).')
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix21')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix21 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix21. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix21, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'RES once: game adv 120 s, no connect -> web adv 120 s, then all off.'
Write-Host 'Web test: RES, wait game window expire, connect page in web window,'
Write-Host 'within 120 s open web page v12, connect iOS/Android/computer, check status/stats, disconnect.'
Write-Host 'If iOS still unknown service, forget device / toggle Bluetooth once, then retry.'
Write-Host 'After web disconnect advertising stays off; RES again for game. Pairing preserved.'
