# Incremental fix15 -> fix16 (short tag pgp-adv7-s430-fix16).
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix16; never touches
# pp_device_material.h. No files written on any mismatch.
# fix16: only two changes. (1) WEB ON advertising restored to the
# fix14 packet (flags + web service UUID via addService, device
# name in scan response); the fix15 hand-built name+UUID packet
# was not discovered by computer Chrome. Game adv save/restore,
# stats/strategy/battery/ADV countdown/LED behavior = fix15.
# (2) Stats reset: web page v9 reset button (command 4) and
# Serial "RESET STATS" zero caught/fled/spins/disconnects (RAM).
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
  if (Test-Path -LiteralPath ($f + '.bak-fix16')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix16')"
  }
}
$SketchCpp = [IO.File]::ReadAllText($Files.UpgradeCpp).Replace("`r`n","`n")
if (-not $SketchCpp.Contains('fix15: name+UUID in primary web adv packet')) {
  throw 'Sketch pp_plusplus_upgrade.cpp is not fix15. No files written.'
}
if ($SketchCpp.Contains('fix16: restore fix14')) {
  throw 'Sketch pp_plusplus_upgrade.cpp already fix16. No files written.'
}
$PackagedCpp = [IO.File]::ReadAllText($SrcCpp).Replace("`r`n","`n")
foreach ($Marker in @('fix16: restore fix14 WEB ON advertising',
                      'Bluefruit.Advertising.addService(gWebService)',
                      'resetCatchStats',
                      'RESET STATS')) {
  if (-not $PackagedCpp.Contains($Marker)) {
    throw "Packaged pp_plusplus_upgrade.cpp is not fix16 (missing: $Marker). No files written."
  }
}
if ($PackagedCpp.Contains('kWebAdvData')) {
  throw 'Packaged pp_plusplus_upgrade.cpp still has fix15 adv packet. No files written.'
}
$script:Contents = @{}
foreach ($Key in $Files.Keys) {
  $script:Contents[$Key] = [IO.File]::ReadAllText($Files[$Key]).Replace("`r`n","`n")
}
if (-not $script:Contents['Ino'].Contains('pgp-adv7-s430-fix15')) {
  throw 'Sketch .ino is not fix15 (build tag missing). No files written.'
}
function Replace-Exact {
  param([string]$Key,[string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents[$Key],[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "$Key expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents[$Key] = $script:Contents[$Key].Replace($Old,$New)
}
Replace-Exact 'Ino' 'pgp-adv7-s430-fix15' 'pgp-adv7-s430-fix16'
$CommentPattern = '(?m)^// Anti-duplicate mock sleep generation[^\r\n]*$'
$CommentCount = ([regex]::Matches($script:Contents['SleepPolicy'],$CommentPattern)).Count
if ($CommentCount -ne 1) { throw "SleepPolicy comment expected 1 match, found $CommentCount. No files written." }
$script:Contents['SleepPolicy'] = [regex]::Replace($script:Contents['SleepPolicy'],$CommentPattern,'// Anti-duplicate mock sleep generation (pgp-adv7-s430-fix16, RAM-only dedupe).')
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix16')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
foreach ($Key in @('Ino','SleepPolicy')) {
  [IO.File]::WriteAllText($Files[$Key],$script:Contents[$Key],$Utf8NoBom)
}
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Write-Host 'pgp-adv7-s430-fix16 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix16. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix16, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'STATUS must show web=off sleepActualTargetMin=430 strategy=ALL caught=0.'
Write-Host 'Web test: game disconnected, Serial WEB ON (expect Web adv: advertising web service UUID),'
Write-Host 'within 120 s open web page v9 in Chrome/Bluefy, connect, press stats reset, disconnect.'
Write-Host 'Serial RESET STATS also zeroes caught/fled/spins/disconnects.'
Write-Host 'After web disconnect game advertising auto-restores; reconnect Pokemon GO.'
