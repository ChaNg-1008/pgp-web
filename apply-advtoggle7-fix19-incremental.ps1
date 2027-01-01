# Incremental fix18 -> fix19 (short tag pgp-adv7-s430-fix19).
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix19; never touches
# pp_device_material.h. No files written on any mismatch.
# fix18 on-device: WEB ON start retry=FAIL (flags/service/name ok,
# advBytes=21 scanBytes=19). Bluefruit Advertising.start() hides
# the SoftDevice error; type/interval/fast-timeout were already
# forced to defaults in fix17/18, so inherited _adv_param fields
# (filter_policy/whitelist, PHY, channel mask, peer address) are
# the remaining suspects. fix19 keeps the same packet bytes but
# configures/starts web advertising directly via
# sd_ble_gap_adv_set_configure + sd_ble_gap_adv_start with clean
# params (connectable+scannable undirected, FP_ANY no whitelist,
# 1M PHY, all channels, no peer, 20 ms, 120 s SD duration),
# logs cfgErr/startErr + handle, and stops the SD adv set on
# restore. Bluefruit Advertising params are no longer touched
# for web adv. Game adv packet is 28/31 bytes so the web
# UUID128 cannot be appended to it; packet swap remains.
# Page v11 unchanged.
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
  if (Test-Path -LiteralPath ($f + '.bak-fix19')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix19')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix18: WEB ON advertising start fallback')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix18. No files written.'
}
if ($SketchCpp.Contains('fix19: direct SoftDevice web advertising')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix19. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix19: direct SoftDevice web advertising',
                      'sd_ble_gap_adv_set_configure',
                      'BLE_GAP_ADV_FP_ANY',
                      'sd_ble_gap_adv_stop(gWebAdvSdHandle)')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix19 (missing: $Marker). No files written."
  }
}
if ($PackagedCpp.Contains('kWebAdvData')) {
  throw 'Packaged pp_plusplus_upgrade.cpp still has hand-built adv packet. No files written.'
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix18')) {
  throw 'Sketch .ino is not fix18 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix18' 'pgp-adv7-s430-fix19'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix19, RAM-only dedupe).')
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix19')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix19 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix19. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix19, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'STATUS must show web=off sleepActualTargetMin=430 strategy=ALL.'
Write-Host 'Web test: game disconnected, Serial WEB ON (expect Web adv: sd attempt=0 handle=0 cfgErr=0x0 startErr=0x0, then flags/service/name/start ok advBytes=21 scanBytes=19),'
Write-Host 'within 120 s open web page v11 in Chrome/Bluefy, connect, check status/stats, disconnect.'
Write-Host 'If cfgErr/startErr is non-zero or start=FAIL, paste the Web adv sd lines before retrying.'
Write-Host 'After web disconnect game advertising auto-restores; reconnect Pokemon GO.'
