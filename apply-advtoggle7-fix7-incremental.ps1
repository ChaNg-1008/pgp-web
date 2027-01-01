# Incremental fix6 -> fix7 (short tag pgp-adv7-s430-fix7) for advtoggle7.
# Run from Downloads with upgrade-advtoggle7 folder beside this script.
# Exact-match only; backs up .bak-fix7; never touches pp_device_material.h.
# fix7: fix6 booted, STATUS/fresh pair/auto-button worked, but every
# reconnect stalled after auth25 (no ServiceD CCCD, no sleep writes)
# until the app sent fresh-pair 0x18 and repair18 reset pairing.
# advtoggle6 (no extra GATT service) reconnected and delivered sleep.
# fix7 gates the upgrade/Web GATT service behind explicit Serial
# "WEB ON": default boot keeps the exact advtoggle6 topology so game
# reconnect/sleep behave as proven. For a web settings session send
# WEB ON, use the page, then reboot (RES) to remove the service
# before Pokemon GO reconnect. STATUS shows web=off/ready/unavailable.
# sleep430/dedupe, adv OFF non-scannable, 120 s adv timeout kept.
# LED restores advtoggle6 nored: fully off while connected/authenticated;
# only advertising-unconnected status LED (+ unconnected low-battery red).
$ErrorActionPreference = 'Stop'
$SketchDir = Join-Path $env:USERPROFILE 'Downloads\XA'
$Seg1 = -join ([char[]](0x539F,0x59CB,0x6A94,0x6848))
$SketchDir = Join-Path $SketchDir $Seg1
$SketchDir = Join-Path $SketchDir 'OK\pgpemu_nrf52_plusplus_exp'
$SrcDir = Join-Path $PSScriptRoot 'upgrade-advtoggle7'
$Files = @{
  Ino = Join-Path $SketchDir 'pgpemu_nrf52_plusplus_exp.ino'
  UpgradeCpp = Join-Path $SketchDir 'pp_plusplus_upgrade.cpp'
  UpgradeH = Join-Path $SketchDir 'pp_plusplus_upgrade.h'
}
$SrcCpp = Join-Path $SrcDir 'pp_plusplus_upgrade.cpp'
$SrcH = Join-Path $SrcDir 'pp_plusplus_upgrade.h'
foreach ($f in @($Files.Values) + @($SrcCpp,$SrcH)) {
  if (-not (Test-Path -LiteralPath $f)) { throw "Missing file: $f" }
  if (Test-Path -LiteralPath ($f + '.bak-fix7')) {
    throw "Backup already exists; refusing to overwrite: $($f + '.bak-fix7')"
  }
}
$Contents = [IO.File]::ReadAllText($Files.Ino).Replace("`r`n","`n")
function Replace-Exact {
  param([string]$Old,[string]$New)
  $Old = $Old.Replace("`r`n","`n"); $New = $New.Replace("`r`n","`n")
  $Count = ([regex]::Matches($script:Contents,[regex]::Escape($Old))).Count
  if ($Count -ne 1) { throw "Ino expected 1 exact match, found $Count. No files written. Pattern: $Old" }
  $script:Contents = $script:Contents.Replace($Old,$New)
}
Replace-Exact 'pgp-adv7-s430-fix6' 'pgp-adv7-s430-fix7'
foreach ($f in @($Files.Values)) {
  Copy-Item -LiteralPath $f -Destination ($f + '.bak-fix7')
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($Files.Ino,$Contents,$Utf8NoBom)
Copy-Item -LiteralPath $SrcCpp -Destination $Files.UpgradeCpp -Force
Copy-Item -LiteralPath $SrcH -Destination $Files.UpgradeH -Force
Write-Host 'pgp-adv7-s430-fix7 incremental applied successfully.'
Write-Host 'Backups use suffix .bak-fix7. pp_device_material.h was not touched.'
Write-Host 'Open the exact .ino, confirm build tag pgp-adv7-s430-fix7, upload Seeed XIAO nRF52840 + S140 7.3.0.'
Write-Host 'Serial Monitor 115200: expect upgrade registration gated behind WEB ON, loop running, STATUS web=off.'
