# Incremental fix21 -> fix22 (short tag pgp-adv7-s430-fix22).
# Exact-match only; backs up .bak-fix22; never touches
# pp_device_material.h. No files written on any mismatch.
# LED only: game advertising = blue solid; web advertising =
# green blink 500 ms on / 500 ms off; connected or adv off =
# all off. Nothing else changes from fix21.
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
  if (Test-Path -LiteralPath ($f + '.bak-fix22')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix22')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix21: RES sequence')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix21. No files written.'
}
if ($SketchCpp.Contains('fix22: LED only')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix22. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix22: LED only',
                      'green blink 500 ms on / 500 ms off',
                      'fix21: RES sequence',
                      'sd_ble_gap_adv_set_configure')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix22 (missing: $Marker). No files written."
  }
}
if ($PackagedCpp.Contains('kWebAdvData')) {
  throw 'Packaged pp_plusplus_upgrade.cpp still has hand-built adv packet. No files written.'
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix21')) {
  throw 'Sketch .ino is not fix21 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix21' 'pgp-adv7-s430-fix22'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix22, RAM-only dedupe).')
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix22')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix22 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix22. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix22, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'LED test: RES -> blue solid (game adv 120 s); no connect ->'
Write-Host 'green blink 500 ms on/off (web adv 120 s); then all off.'
Write-Host 'Connected (game or web) = LED all off. Red charge LED is hardware.'
