# PGP advtoggle7-webstats upgrade

Build tag:

```text
pgp-adv7-s430-fix4
```

Base: `advtoggle6-nored-sleepnight` on regular Seeed XIAO nRF52840,
Seeed nRF52 core + SoftDevice S140 7.3.0.

## Apply

Keep these together in the same folder, for example `Downloads`:

```text
apply-advtoggle7-webstats.ps1
rollback-advtoggle7-webstats.ps1
upgrade-advtoggle7\
```

Run in PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\Dennis\Downloads\apply-advtoggle7-webstats.ps1"
```

The script:

- exact-matches the current advtoggle6 files before writing anything;
- fails without partial writes if a pattern is missing or duplicated;
- backs up every modified file with suffix `.bak-advtoggle7`;
- installs `pp_plusplus_upgrade.h/.cpp`, `pp_identity_profile.h`, and the
  slot-2 material template;
- never reads or writes `pp_device_material.h`;
- writes `.advtoggle7-manifest.txt` in the sketch folder.

Then open exactly:

```text
C:\Users\Dennis\Downloads\XA\原始檔案\OK\pgpemu_nrf52_plusplus_exp\pgpemu_nrf52_plusplus_exp.ino
```

Confirm the build tag ends with `pgp-adv7-s430-fix4`, select
**Seeed XIAO nRF52840 + S140 7.3.0**, and upload.

## Rollback

```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\Dennis\Downloads\rollback-advtoggle7-webstats.ps1"
```

Rollback restores all modified files from `.bak-advtoggle7`, removes the new
upgrade files, and keeps the backups. Re-upload the restored sketch to return
to `advtoggle6-nored-sleepnight`. It does not touch `pp_device_material.h`.
Settings/stats files in InternalFS (`/upgrade_settings.bin`,
`/upgrade_stats.bin`) and the sleep anti-duplicate record
(`/sleep_dedupe.bin`) are left in place and ignored by the old firmware.
Keeping `/sleep_dedupe.bin` means reflashing advtoggle7 later still knows
which session end date was already generated. Formatting InternalFS would
erase it.

## Implemented now

- Serial commands: `HELP`, `ADV ON`, `ADV OFF`, `STATUS`, `STATS`, `LOG`,
  `CLEAR PAIRING`, `RESET STATS`, `CLEAR LOG`, and `SET ...` commands,
  including `SET SLEEP_MINUTES 430` (actual credited minutes, 91-720).
- Removed the 5-second Serial advertising-status output.
- Advertising no-connection timeout is now 120 seconds. Connection pauses
  the countdown; normal disconnect gets a fresh 120 seconds.
- Web Bluetooth settings service and `upgrade-advtoggle7/web-bluetooth.html`.
  The page must be served over HTTPS or localhost and used in Android Chrome.
  It only works while advertising is ON and Pokémon GO is disconnected.
  There is no PIN, so only enable advertising in a trusted environment.
- Catch strategy: catch new and/or registered Pokémon. Classification uses
  the LED payload colors; steady green/yellow is treated as new.
- Fixed press delay 0-5000 ms plus optional random delay 0-5000 ms.
- Persistent stats and a bounded 64-event ring log, queryable by Serial and
  Web Bluetooth. Caught/fled/items are labelled **observed** because they are
  inferred from LED effect patterns after a press, not server-confirmed.
- Web/Serial pairing clear through the existing reset path.
- Configurable desired actual sleep duration: default **430 minutes
  (7h10)**, settable in Web Bluetooth (hours + minutes) or Serial
  (`SET SLEEP_MINUTES n`), validated to 91-720 minutes and persisted in
  `/upgrade_settings.bin` across reboot, reflash, and pairing clear.
  Exact donor encoding verified from the uploaded
  `pp_sleep_export.cpp`: `kDonorSleepLogTransitions` contains 16
  little-endian uint16 entries, low 12 bits = minute offset and high
  4 bits = stage code. Donor onset is offset 24 and wake is offset
  417, so credited sleep is 393 minutes (6h33) inside a 496-minute
  window (22:44-07:00 Taipei). The 103 minutes outside onset-wake are
  24 before onset + 79 after wake. For configured actual minutes A,
  transitions inside onset-wake are scaled to A, wake becomes 24+A,
  final window becomes A+103, and end remains 07:00 Taipei. Default
  A=430 gives a 533-minute window, **22:07-07:00**, expected to
  credit 7h10.
  `STATUS` and the web page show target actual minutes, window, and
  start/end. Changing the setting does not clear same-date dedupe and
  does not regenerate that date's session. Exact credited minutes still
  need profile readback after the first generated session. The apply
  script exact-matches the verified donor transition table,
  `kDonorSleepLogEndMinute = 496`, session-start calculation, and
  transition copy; any mismatch stops before writing any file.
- Anti-duplicate mock sleep generation: when the original sleep policy
  decides to generate a session, its Taipei session-end date is recorded
  in InternalFS `/sleep_dedupe.bin`. Initialize/re-pair (`repair18`),
  Serial/Web `CLEAR PAIRING`, reboot, reflash, stats reset, and log clear
  do not clear that record, so the same session-end date is suppressed
  instead of generating/sending again. Serial logs
  `Duplicate mock sleep session suppressed; session end anchor 0x...`.
  If pairing is cleared before any session was generated that date, the
  first generation is not blocked. The next distinct date still uses the
  original initial/18-hour policy unchanged.
- Battery voltage via XIAO `PIN_VBAT`/`VBAT_ENABLE` when the Seeed variant
  defines them. The divider is enabled only during measurement and returned
  to INPUT afterward. Low-battery advertising stop is disabled on USB power
  and ignored for implausible readings, so USB-only use is not blocked.
- Power profiles change advertising interval and preferred connection
  interval/timeout: balanced, low power, performance.
- LED (advtoggle6 nored behavior): fully off while connected or
  authenticated; only the advertising-and-unconnected status LED stays
  on, plus fast red low-battery warning while unconnected. Off when
  advertising is off.
- Firmware/uptime/connection-count status by Serial and Web Bluetooth.
- 60-second hardware watchdog, paused in System OFF/debug, with watchdog
  boot count and error/event logging.
- Compile-time identity slots 1-4. Slot 1 is the existing
  `pp_device_material.h`. Other slots require your own generated
  `pp_device_material_slotN.h`, changing `PP_IDENTITY_SLOT` in
  `pp_identity_profile.h`, clearing pairing, and rebuilding. Runtime identity
  switching is not implemented because current material is compile-time
  constant-bound; the Web/Serial desired-slot setting only records intent.

## Future placeholders only

Persisted and exposed in Web Bluetooth, but deliberately not applied yet:

- Bluetooth TX power adjustment;
- configurable mock-sleep start/end (duration is enabled; end remains
  fixed at 07:00 Taipei and start is derived);
- configurable/removing the 18-hour sleep generation interval;
- separate auto-catch/auto-spin switches. PokéStop prompts therefore keep
  the current always-press behavior in this build.

Sleepnight end is unchanged at 07:00 Taipei. The default window is now
533 minutes (22:07-07:00), derived above for an expected 430 actual
minutes; advtoggle6's 496-minute window was observed as 393 actual
minutes. The sleep-data setting can disable generation.

Transition note: advtoggle6 never wrote `/sleep_dedupe.bin`, so the first
advtoggle7 flash cannot know that advtoggle6 already generated a session
earlier that same date. If today's sleep reward was already received under
advtoggle6, do not initialize/re-pair again that date after flashing. Once
advtoggle7 itself generates a session, the anti-duplicate record protects
that date across pairing clear, reboot, and reflash (unless InternalFS is
formatted).

## Verification checklist

1. Serial Monitor 115200: no 5-second status lines.
2. Send `HELP`, then `STATUS`.
3. Send `ADV OFF`; confirm the board is not scannable.
4. Send `ADV ON`; confirm it advertises and turns off after 120 s unconnected.
5. Connect Pokémon GO, normal disconnect, confirm a fresh 120 s window.
6. Web Bluetooth is gated (fix7): send Serial `WEB ON` first, disconnect
   Pokémon GO, open the Web Bluetooth page over HTTPS/localhost, connect,
   change a setting, save, disconnect, reconnect and read it back.
7. After a Web session, reboot (RES) to remove the web GATT service,
   then reconnect Pokémon GO and confirm no initialize prompt and sleep
   state was not armed by the Web disconnect.
8. Test catch-new/catch-registered and delay settings with `STATS`/`LOG`.
9. Check `STATUS` battery mV against a meter before relying on low-battery
   cutoff, especially before TP4056/battery assembly is confirmed.
10. Leave it connected/idle long enough to confirm no watchdog reset loop;
    `STATUS`/`STATS` shows watchdog boot count.
11. Sleep anti-duplicate: after a session generates, Serial shows
    `Mock sleep session generation recorded; session end anchor 0x...` and
    `STATUS` shows the same `lastSleepSessionEnd`. Then clear pairing /
    initialize and reconnect the same date: Serial must show
    `Sleep anti-duplicate record preserved across pairing reset` and
    `Duplicate mock sleep session suppressed`, with queued descriptor
    count 0 and no second sleep stream. Do this test only on a date whose
    reward you are willing to spend on verification.
12. Next distinct date, after the original 18-hour policy allows it,
    confirm a new session generates normally.
13. Sleep duration: `STATUS` must show `sleepActualTargetMin=430`,
    `sleepWindowMin=533`, `sleepStartTaipei=22:07`,
    `sleepEndTaipei=07:00` by default. In Web Bluetooth, change the
    desired actual sleep, save, disconnect, reconnect, and read it back;
    also test Serial `SET SLEEP_MINUTES 430`. Values below 91 or above
    720 must be rejected. After the next generated session, check the
    Pokémon GO profile credited duration against the target and report
    any difference for recalibration.

## Verification status of this package

Static checks only: PowerShell scripts are ASCII; the exact sleep
transformation was simulated against copies of the uploaded
`pp_sleep_export.h/.cpp`, and the generated transition-scaling code plus
upgrade module pass local C++ syntax checks. Arduino compile, credited
7h10 profile readback, and on-device behavior still need the checklist
above.

## fix2 (2026-12-30)
Serial STATUS no-reply after fix1 flash: publish* BLE writes are now
guarded until services are begun, watchdog starts on first loop tick,
ppUpgradeLoop (Serial) runs before the main loop tick, and boot stage
lines are printed. Users already on fix1: run
apply-advtoggle7-fix2-incremental.ps1 instead of the full apply script.
Note: if advertising is OFF the board may enter System OFF and ignore
Serial; press RES once to toggle advertising ON, then send STATUS.

## fix3 (2026-12-30)
fix2 still stopped after the reset-button config line with no upgrade stage
logs. Root cause is not proven, but two defects are clear: ppUpgradeBegin
ran before Serial.begin() inside the original boot sequence (so its log was
lost), and boot-time InternalFS stats writing happened before loop/Serial
processing. fix3 starts Serial in setup() before ppUpgradeBegin, adds
granular `PGP boot stage:` lines around setup, lifecycle BLE config,
persistent reload, service setup, GAP preferences, advertising toggle and
loop entry, defers the boot stats save to the loop, and processes Serial
first every loop regardless of advertising state. Advertising OFF still
stays non-scannable; USB Serial remains answerable.

Users already on fix2: download the new ZIP, unzip to Downloads, run
apply-advtoggle7-fix3-incremental.ps1 (no rollback), upload, then copy every
`PGP boot stage:` line and send STATUS. If it still stops, the last stage
line pinpoints the hanging step in one flash.

## fix4 (2026-12-30, short tag pgp-adv7-s430-fix4)

fix3 boot log stopped after `setup services: upgrade services done`;
`start advertising` stages and `loop running` never appeared and STATUS
did not answer. The next boot call is `start_advertising()`. Most likely
defect: `ppUpgradeBootStage()` called `Serial.begin(115200)` and
`Serial.flush()` on every stage; re-beginning USB CDC mid-boot can drop
buffered output and wedge on re-enumeration/flush before loop/Serial
processing. fix4 begins Serial exactly once in `ppUpgradeBegin()`,
BootStage only prints (flush only when the host port is open), and a
100 ms software timer processes Serial commands from `ppUpgradeBegin()`
until the first loop tick, printing a `waiting for loop; serial alive`
heartbeat every 5 s if boot stalls. The timer never starts advertising,
so adv OFF remains non-scannable while USB Serial STATUS still answers.
Stage logs were added around the advertising branch,
`ppStartAdvertising()`, and the adv OFF branch.

Users already on fix3: download the new ZIP, unzip to Downloads, run
`apply-advtoggle7-fix4-incremental.ps1` (no rollback; backups
`.bak-fix4`; `pp_device_material.h` untouched), confirm build tag
`pgp-adv7-s430-fix4`, upload Seeed XIAO nRF52840 + S140 7.3.0.
Expected Serial: `start advertising: initialize toggle`, toggle ON/OFF,
`before adv branch`, then either `before ppStartAdvertising` /
`ppStartAdvertising returned` or the adv OFF branch line, then
`original boot sequence returned; entering loop` and
`loop running; type STATUS`. `STATUS` must reply
`PGP status build=pgp-adv7-s430-fix4 ... sleepActualTargetMin=430
sleepWindowMin=533 sleepStartTaipei=22:07 sleepEndTaipei=07:00 ...`.
Build tags stay short from fix4 onward.

## fix5 (2026-12-30, short tag pgp-adv7-s430-fix5)

fix4 proved the split: `STATUS` answered from the 100 ms timer
(`adv=OFF`, `battery_mV=0`, `usb=no`, sleep 430/533, 22:07-07:00) and
the `waiting for loop` heartbeat repeated, but the main task never
left the boot sequence after `setup services: upgrade services done`.
Prime suspect: `ppUpgradeBegin()` called `Serial.begin()` before the
original boot sequence began Serial itself, and the timer task then
touched Serial (`processSerial`/heartbeat) while the main task was
printing/flushing boot stage lines - two tasks on USB CDC during boot.
fix5 removes all of that: `ppUpgradeBegin()` only stores callbacks,
BootStage only prints (no begin/flush/processSerial), no timer touches
Serial, InternalFS settings/stats/dedupe reload and initial
characteristic publish are deferred to the first loop tick, and Serial
is handled only from `ppUpgradeLoop()` on the main task, as in
advtoggle6. `STATUS` now refreshes battery/USB first; USB is VBUS
detect OR an open CDC port (fix4 reported `usb=no`/`battery_mV=0`
because `updateBattery()` only ran in the loop that never started).
Advertising OFF remains non-scannable; adv ON timeout remains 120 s.

Users already on fix4: download the new ZIP, unzip to Downloads, run
`apply-advtoggle7-fix5-incremental.ps1` (no rollback; backups
`.bak-fix5`; `pp_device_material.h` untouched), confirm build tag
`pgp-adv7-s430-fix5`, upload Seeed XIAO nRF52840 + S140 7.3.0.
Expected Serial: boot banner, lifecycle/gap/setup-services stages,
`reload persistent: deferred to first loop`, `start advertising:`
stages (toggle ON with 120 s window, or OFF branch staying
non-scannable), `original boot sequence returned; entering loop`,
`loop running; type STATUS`, reload-persistent lines, `initial values
published`. `STATUS` must reply `PGP status build=pgp-adv7-s430-fix5
... usb=yes ... sleepActualTargetMin=430 sleepWindowMin=533
sleepStartTaipei=22:07 sleepEndTaipei=07:00 ...` with a plausible
`battery_mV` when a battery is attached. No more `waiting for loop`
heartbeat. If it still stalls, copy the last `PGP boot stage:` line.

## fix6 (2026-12-30, short tag pgp-adv7-s430-fix6)

fix5 flashed and still stopped exactly after
`setup services: upgrade services done`: no start-advertising stage, no
loop, STATUS unanswered (timer removed). The statements between that
line and loop entry are the boot-sequence calls after `setup_services`
returns and before `start_advertising()` first prints: Bluefruit.begin
(registering every queued service/characteristic with the SoftDevice),
persistent-store load, and advertising setup. Prime suspect (medium-high
confidence, not on-device proven): `configAttrTableSize` was raised
8192 -> 10240 and UUID128 count 40 -> 48 in advtoggle7, pushing
SoftDevice RAM past the app RAM origin so `sd_ble_enable` /
`Bluefruit.begin` fails or faults in that gap; fix4's timer task staying
alive while the main task never reached loop fits a main-task
fault/wait, and advtoggle6 with 8192/40 booted fine. Secondary suspect:
registering the extra service/chars (plus a boot-time `snprintf` stack
buffer) inside `setup_services` itself.

fix6: attr table restored to the proven 8192, UUID128 count 44 (one new
vendor base), upgrade GATT service registration deferred to the first
loop tick, every `begin()` return code logged as
`PGP upgrade begin <name> err=0x...`, and a full attr table now degrades
the web service (`ready=no`) instead of wedging boot. Web Bluetooth
filters by device name with `optionalServices`, so the service UUID
does not need to be in the advertising payload. Advertising OFF remains
non-scannable; adv ON timeout remains 120 s; sleep430/dedupe unchanged.

Users already on fix5: download the new ZIP, unzip to Downloads, run
`apply-advtoggle7-fix6-incremental.ps1` (no rollback; backups
`.bak-fix6`; `pp_device_material.h` untouched), confirm build tag
`pgp-adv7-s430-fix6`, upload Seeed XIAO nRF52840 + S140 7.3.0.
Expected Serial: `setup services: upgrade registration deferred to
first loop`, `start advertising:` stages, `original boot sequence
returned; entering loop`, `loop running; type STATUS`, reload-persistent
lines, `PGP upgrade begin service err=0x0` plus one err line per
characteristic, `upgrade services: registered ready=yes`, `initial
values published`. `STATUS` must reply `PGP status
build=pgp-adv7-s430-fix6 ... sleepActualTargetMin=430
sleepWindowMin=533 sleepStartTaipei=22:07 sleepEndTaipei=07:00 ...`.
If it still stalls, copy the last `PGP boot stage:` line; if any
`err=` is non-zero, copy those lines (attr table full = web degraded,
game/Serial should still work).


## fix7 (2026-12-31, short tag pgp-adv7-s430-fix7)

fix6 on-device: boot completed, loop running, upgrade service
registered ready=yes (all err=0x0), STATUS correct (sleep430,
22:07-07:00), fresh pair authenticated, auto-button worked, normal
disconnect armed sleep. But every reconnect stalled after auth24/25
visible blob + compact ServiceD arm: no ServiceD CCCD, no sleep
writes, then the app sent fresh-pair 0x18 and repair18 reset pairing
(repeatable). advtoggle6, whose GATT table has no extra service,
reconnected (ServiceD CCCD -> compact lane -> sleep writes) and
delivered sleep. Root cause is not proven; the prime suspect
(medium confidence) is the extra upgrade GATT service registered
after Bluefruit.begin changing the topology/handle layout the app
validates on the reconnect path, while the fresh-pair path tolerates
it. Secondary suspects (connection preferences, periodic status
publish) remain in fix7, so if reconnect still fails with web=off,
they are next to bisect.

fix7: the upgrade/Web GATT service is NOT registered at boot. Default
boot keeps the exact advtoggle6 topology; Serial STATUS shows
`web=off`. Send Serial `WEB ON` only for a web settings session
(registration is fail-soft, err lines logged, STATUS shows
`web=ready`/`web=unavailable`); it cannot be unregistered, so reboot
(RES) afterwards to remove it before Pokemon GO reconnect. sleep430/
dedupe, adv OFF non-scannable, 120 s adv timeout unchanged. LED
restores advtoggle6 nored: fully off while connected/authenticated
(fix6 lit green/blue patterns after connection); only the
advertising-unconnected status LED remains, plus unconnected
low-battery red warning.

Users already on fix6: download the new ZIP, unzip to Downloads, run
`apply-advtoggle7-fix7-incremental.ps1` (no rollback; backups
`.bak-fix7`; `pp_device_material.h` untouched), confirm build tag
`pgp-adv7-s430-fix7`, upload Seeed XIAO nRF52840 + S140 7.3.0.
Expected Serial: `setup services: upgrade registration gated behind
WEB ON`, `loop running; type STATUS`, no upgrade begin err lines at
boot. `STATUS` must reply `PGP status build=pgp-adv7-s430-fix7 ...
web=off ... sleepActualTargetMin=430 sleepWindowMin=533
sleepStartTaipei=22:07 sleepEndTaipei=07:00 ...`. Reconnect test:
fresh pair once if prompted, normal disconnect, reconnect must go
authenticated -> auth24/25 -> ServiceD CCCD -> sleep writes with NO
initialize prompt and NO fresh-pair 0x18 reset; check the profile
credited sleep against 7h10.

## fix8 (2026-12-31, short tag pgp-adv7-s430-fix8)

fix7 on-device: web=off, LED fully off while connected, fresh pair
authenticated, auto-button worked, normal disconnect armed sleep --
but reconnect still stalled after auth24/25 visible blob + compact
ServiceD arm and the app asked to initialize again. So the web GATT
topology was NOT the cause. Remaining advtoggle7 side effects around
the game connection, bisected in fix8 by restoring advtoggle6
connection behavior exactly:

- Connection preferences: fix6/fix7 overwrote the original
  ppConfigureGapPreferences() values with setConnInterval(6, 24) +
  setConnSupervisionTimeout(500), changing the app-visible GAP PPCP
  characteristic (0x2A04) and preferred connection parameters versus
  advtoggle6 -- the main remaining app-visible difference on the
  reconnect path. ppUpgradeApplyConnectionPreferences() is now a
  no-op; SET POWER still persists the profile and the advertising
  interval still follows it, but connection tuning is disabled
  until reconnect is proven again.
- No periodic upgrade work during a game connection: battery ADC
  (10 s), status publish (1 s; already a no-op while web is
  unregistered), and the LittleFS stats save (30 s when dirty --
  remove + rewrite with sector erase, timed to land inside the
  reconnect auth window) are deferred until disconnected. A web
  settings session still gets its 1 s status publish.
- Disconnect stats save moved out of the BLE disconnect callback
  (where it ran ahead of reconnect-sleep arming and manufacturer
  state refresh) to the first loop tick while disconnected.
- LED GPIO driven only on state change (fix7 did four pinMode +
  digitalWrite every loop iteration); off while connected.
- Bluefruit.autoConnLed(false) called once, not every loop tick.
- Original main loop tick runs before the upgrade loop again.

Kept: sleep430/dedupe, 120 s advertising timeout, adv OFF
non-scannable, Serial STATUS, WEB ON gated registration (reboot
after a web session), LED off while connected. Retained and NOT
bisected yet: configUuid128Count(44) (invisible to the app; needed
for WEB ON), watchdog, Serial processing, button classify/strategy
(defaults press-all, zero delay).

Users already on fix7: download the new ZIP, unzip to Downloads,
run `apply-advtoggle7-fix8-incremental.ps1` (no rollback; backups
`.bak-fix8`; `pp_device_material.h` untouched), confirm build tag
`pgp-adv7-s430-fix8`, upload Seeed XIAO nRF52840 + S140 7.3.0
(close Serial Monitor first). STATUS must show `web=off` and
`sleepActualTargetMin=430 sleepWindowMin=533
sleepStartTaipei=22:07 sleepEndTaipei=07:00`. Reconnect test:
fresh pair once if prompted, normal disconnect, reconnect must go
authenticated -> auth24/25 -> ServiceD CCCD -> sleep writes with
NO initialize prompt and NO fresh-pair 0x18 reset; then check the
profile credited sleep against 7h10 and LED off while connected.

## fix9 (2026-12-31, short tag pgp-adv7-s430-fix9)

fix8 on-device: STATUS web=off correct, fresh pairing needed
initialize twice (first attempt fails, second succeeds), and normal
disconnect/reconnect still stalled after auth24/25 visible blob +
compact ServiceD arm, asking to initialize. Ruled out so far: web
GATT topology (fix7 web=off), connection preferences / PPCP and
periodic battery/status/stats work during the connection (fix8).
A repeatable stall with no ServiceD CCCD and no sleep writes means
the app is not accepting the reconnect auth completion; remaining
advtoggle6 -> advtoggle7 differences are mostly invisible or timing,
so fix9 is a bundle bisect making the game path advtoggle6-equivalent:

- `configUuid128Count(44)` back to the original 40. WEB ON gated
  registration remains, but may fail soft (logged err, web
  unavailable) if the original 40 vendor UUIDs are fully used;
  acceptable for this diagnostic build, reboot after a web session.
- Advertising interval back to `REAL_PLUSPLUS_ADV_INTERVAL_UNITS`;
  power-profile interval substitution removed.
- `upgradeSetAdvertising` no longer calls
  `Bluefruit.Advertising.restartOnDisconnect(false)` (a persistent
  side effect if ADV OFF was ever sent via Serial/Web). The original
  advtoggle6 `restartOnDisconnect(false)` sites in `start_advertising`
  and `processAdvertisingTimeout` are kept; the fix9 incremental
  script matches the `upgradeSetAdvertising` site by its unique
  trailing `else if` context (the bare restart+stop pair occurs
  twice in the sketch).
- Upgrade loop completely inert during a game connection: no Serial
  processing (STATUS works while disconnected / in a web session),
  watchdog never started or fed, no periodic work. Only the LED
  state-change drive runs (off while connected).
- Battery ADC disabled: STATUS `battery_mV=0`, low-battery cutoff
  off, no SAADC reference/resolution or VBAT_ENABLE pin changes.
- Boot-stage Serial prints retired; they also ran inside the
  disconnect -> start_advertising path on every reconnect cycle.
- Connect/disconnect/pairing-reset/advertising callbacks do no
  stats, event-log, InternalFS, or Serial work (fix6-fix8 did an
  InternalFS open/read plus prints inside the repair18 callback).
- Button classify is the exact advtoggle6 mapping (0x1b Pokestop,
  0x0f Pokemon, ack pattern); 3 s prompt dedupe, outcome stats, and
  steady-color press removed. Catch strategy forced always-press
  and press delay forced 0 regardless of persisted settings.
- Boot reload loads settings + sleep dedupe only, not the stats file.

Kept: sleep430/dedupe, 120 s advertising timeout, adv OFF
non-scannable, Serial STATUS while disconnected, WEB ON gated
registration, LED off while connected, original GAP preferences,
original main-tick-first loop order. If fix9 reconnects without
initialize, re-enable the bisected features one at a time (watchdog,
Serial-during-connection, ADC, stats, classify extras, UUID128 44 /
web, power-profile interval) to find the culprit. If fix9 still
stalls after auth25, the next suspects are the sleep430/dedupe
changes themselves, the button-runtime restructure, the lifecycle
disconnect-tail restructure, and upgrade code/RAM size.

Users already on fix8: download the new ZIP, unzip to Downloads,
run `apply-advtoggle7-fix9-incremental.ps1` (no rollback; backups
`.bak-fix9`; `pp_device_material.h` untouched), confirm build tag
`pgp-adv7-s430-fix9`, upload Seeed XIAO nRF52840 + S140 7.3.0
(close Serial Monitor first). STATUS while disconnected must show
`web=off`, `battery_mV=0`, `sleepActualTargetMin=430
sleepWindowMin=533 sleepStartTaipei=22:07 sleepEndTaipei=07:00`.
Reconnect test: fresh pair if prompted, normal disconnect,
reconnect must go authenticated -> auth24/25 -> ServiceD CCCD ->
sleep writes with NO initialize prompt and NO fresh-pair 0x18
reset; then check profile credited sleep against 7h10.

## fix10 (2026-12-31, short tag pgp-adv7-s430-fix10)

fix9 on-device result: fresh pairing needed initialize twice, then
connected; normal disconnect/reconnect still asked to initialize
(stall after auth24/25). Ruled out so far: Web GATT topology,
connection preferences, periodic work, uuid128 count, advertising
interval, restartOnDisconnect, Serial/watchdog in loop, battery
ADC, boot prints, callback stats, button classify.

fix10 is the strongest diagnostic: advtoggle6 exact game path +
sleep430 encoding + 120 s advertising + minimal STATUS/ADV, with
the upgrade module reduced to an inert stub.

- `pp_plusplus_upgrade.cpp` is now a minimal stub: no BLE
  service/characteristic objects, no stats/event/settings storage,
  no web registration, no watchdog, no battery ADC. This also
  removes the upgrade code/RAM size difference vs advtoggle6.
- `pp_button_runtime.cpp` restored to the exact advtoggle6 inline
  prompt handling (DeferredButton refactor removed).
- `pp_app_lifecycle.cpp` disconnect tail restored to the exact
  advtoggle6 tail (web-session branch removed).
- Sleep430 hard-coded 430/533 in `pp_sleep_export.cpp`; no
  settings file or upgrade accessor calls in the sleep path.
- Sleep dedupe is RAM-only in the reconnect path: loaded once and
  saved only on disconnected loop ticks; no InternalFS IO inside
  any BLE callback or sleep-policy call.
- Kept: sleep430/dedupe, 120 s advertising, adv OFF
  non-scannable, Serial STATUS/ADV ON/OFF while disconnected,
  LED off while connected, advertising status LED.
- Disabled in fix10: Web Bluetooth (`WEB ON` prints a notice),
  catch strategy/delay, stats/log, battery voltage, watchdog,
  configurable sleep duration (fixed 430).

If fix10 reconnects without initialize, re-enable features one at
a time to find the culprit. If fix10 still stalls after auth25,
the remaining differences are the sleep430 transition encoding
itself, the 120 s advertising timeout, the .ino hook call sites
(all no-ops), and the compile-time identity slot include; the
next step is advtoggle6 + sleep430 encoding only, with no upgrade
files linked at all.

Users already on fix9: download the new ZIP, unzip to Downloads,
run `apply-advtoggle7-fix10-incremental.ps1` (no rollback;
backups `.bak-fix10`; `pp_device_material.h` untouched), confirm
build tag `pgp-adv7-s430-fix10`, upload Seeed XIAO nRF52840 +
S140 7.3.0 (close Serial Monitor first). STATUS while
disconnected must show `web=off`, `battery_mV=0`,
`sleepActualTargetMin=430 sleepWindowMin=533
sleepStartTaipei=22:07 sleepEndTaipei=07:00`. Reconnect test:
fresh pair if prompted, normal disconnect, reconnect must go
authenticated -> auth24/25 -> ServiceD CCCD -> sleep writes with
NO initialize prompt and NO fresh-pair 0x18 reset; then check
profile credited sleep against 7h10.

Note: the fix10 incremental script matches the sleep-dedupe wrapper comment by pattern (the real sketch comment predates the fix9 tag); a failed exact match writes no files, just re-download the ZIP and rerun.

## fix11 (2026-12-31, short tag pgp-adv6-diag-fix11)

fix10 on-device: fresh pair init once, connected, normal disconnect /
reconnect still asked to initialize. Key log clue: `Persist pair state
open failed via markAuthComplete` and `Sleep generation policy save
skipped: InternalFS unavailable`. If pair state cannot persist to
InternalFS, every reconnect legitimately asks to initialize -- and
advtoggle6 would fail identically on a full/corrupted InternalFS
(advtoggle7 stats/settings/dedupe files are the likely filler). This
may be the root cause of the whole fix6-fix10 reconnect stall.

fix11 = exact advtoggle6 baseline + InternalFS diagnose/repair:

- Boot, before the original boot sequence: list InternalFS root files
  with sizes and total used bytes (`FIX11 FS file:` lines), remove
  advtoggle7 upgrade files (`/upgrade_settings.bin`,
  `/upgrade_stats.bin`, `/sleep_dedupe.bin`, `/upgrade_events.bin`,
  `/upgrade_log.bin`), then write/read/remove a 52-byte probe file
  (pair-state size). Only if listing or probe fails does it format
  InternalFS and probe again. WARNING: format erases pair state,
  advertising toggle, and sleep policy, so a fresh pair is required;
  `pp_device_material.h` is compile-time and unaffected.
- Sleep back to original 6h33 donor encoding (496-minute window,
  22:44-07:00), advertising timeout back to 60 s, 5-second Serial
  status restored, all ppUpgrade hooks removed, upgrade files deleted
  from the sketch (backed up `.bak-fix11`), identity slot include
  removed.

Users already on fix10: download the new ZIP, unzip to Downloads,
run `apply-advtoggle7-fix11-incremental.ps1` (backups `.bak-fix11`;
`pp_device_material.h` untouched), confirm build tag
`pgp-adv6-diag-fix11`, upload Seeed XIAO nRF52840 + S140 7.3.0
(close Serial Monitor first). Boot Serial must show `FIX11 FS:` lines
(file list, removed upgrade files, probe ok). Then fresh pair,
normal disconnect, reconnect must NOT ask to initialize, and the log
must show `Persist pair state via markAuthComplete bytes=52 -> ok`
(not open failed) and sleep policy saved (not skipped). If fix11
reconnects, InternalFS was the culprit; re-add sleep430 and features
one at a time, watching FS file list/used bytes. If fix11 still asks
to initialize with probe ok and pair persist ok, the remaining
suspect is phone/app-side state.

## fix12 (2026-12-31, short tag pgp-adv7-s430-fix12)

fix10 VERIFIED on-device after unpairing in-game and re-pairing:
sleep credited 7h10, reward received, reconnect without initialize,
duplicate sleep suppressed. fix11 baseline diagnostic is NOT needed
and must NOT be applied. Remaining defect: after USB replug STATUS
shows `pairingStage=0`; log has `Persist pair state open failed` /
`InternalFS unavailable`, so pair state / sleep policy / adv toggle
do not persist across reboot.

fix12 = fix10 unchanged (sleep430, 120 s adv, STATUS/ADV, LED off
while connected, RAM dedupe) + boot InternalFS diagnose/repair
before pair-state load: list root files + used bytes (`FIX12 FS
file:` lines), remove advtoggle7 upgrade files
(`/upgrade_settings.bin`, `/upgrade_stats.bin`,
`/upgrade_events.bin`, `/upgrade_log.bin`; NOT `/sleep_dedupe.bin`,
fix10 dedupe uses it), 52-byte probe, format ONLY if listing/probe
fails. WARNING: format erases pair state, adv toggle, and sleep
policy (fresh pair required); `pp_device_material.h` unaffected.

Users on fix10: download the new ZIP, unzip to Downloads, run
`apply-advtoggle7-fix12-incremental.ps1` (.ino only, backup
`.bak-fix12`), confirm tag `pgp-adv7-s430-fix12`, upload Seeed XIAO
nRF52840 + S140 7.3.0 (close Serial Monitor first). Boot Serial must
show `FIX12 FS:` lines. Then fresh pair if prompted, normal
disconnect, USB replug: STATUS `pairingStage` must stay 3, reconnect
must not ask to initialize, log must show `Persist pair state via
markAuthComplete bytes=52 -> ok` (not open failed).

### fix12 compile-fix amendment (2026-12-31)

First fix12 script failed to compile (Arduino 1.8.19, Seeed XIAO
nRF52840, S140 7.3.0): the .ino has no
`using namespace Adafruit_LittleFS_Namespace;`, so `FILE_O_WRITE` /
`FILE_O_READ` were undeclared, and `root.open("/")` missed the
required 2nd mode argument of `File::open`. The amended
`apply-advtoggle7-fix12-incremental.ps1` (same tag
`pgp-adv7-s430-fix12`) fully qualifies both constants and passes
`Adafruit_LittleFS_Namespace::FILE_O_READ` to the root open. It
handles both states: broken fix12 already applied (transforms the
3 lines in place, backup `.bak-fix12-broken`, original `.bak-fix12`
left alone) and still-on-fix10 (applies corrected fix12 directly,
backup `.bak-fix12`). Already-corrected fix12 is refused with no
files written. Re-download the ZIP, unzip to Downloads, rerun the
fix12 script, reopen the .ino, upload.

## fix13 (2026-12-31, short tag pgp-adv7-s430-fix13)

fix12 VERIFIED on-device: after power cycle STATUS `pairingStage=3`,
Serial `ADV ON`, Pokemon GO connected directly without initialize;
sleep 7h10 + reward + dedupe already verified on fix10. Root cause
of the fix6-fix10 reconnect stalls was InternalFS write failure
(pair state never persisted), not the web GATT topology.

fix13 re-adds Web Bluetooth, gated. Boot topology equals fix12
(`web=off`, no web service registered). Serial `WEB ON` while
disconnected registers the web GATT service (service + settings /
status / command / info characteristics) and restarts advertising;
`WEB OFF` disables web writes; reboot (RES) removes the service
entirely. Web page (`upgrade-advtoggle7/web-bluetooth.html`):
status + RAM stats (connections/disconnects/web sessions/uptime),
sleep actual minutes adjustable 91-720 (default 430, window =
actual + 103, end fixed 07:00 Taipei), ADV ON/OFF, clear pairing.
Settings persist in ONE 16-byte file `/web13_settings.bin`, written
only on explicit save with no game session; no stats/event files
(InternalFS space was the root cause). Serial also gains
`SET SLEEP_MINUTES n` and `CLEAR PAIRING`. Lifecycle disconnect
tail regains the web-session branch: a web connection never arms
sleep generation or clears pairing. `pp_sleep_export.cpp` reads
sleep minutes from the upgrade accessor again. UUID128 count
40 -> 46; attribute table stays the proven 8192. LED off while
connected, dedupe, and fix12 FS repair unchanged. Catch strategy /
delay / battery / watchdog remain disabled (re-add one at a time).

Users on fix12: download the new ZIP (now slim: only the latest
.ps1 + README + upgrade-advtoggle7 sources), unzip to Downloads,
run `apply-advtoggle7-fix13-incremental.ps1` (backups `.bak-fix13`;
`pp_device_material.h` untouched), confirm tag
`pgp-adv7-s430-fix13`, upload Seeed XIAO nRF52840 + S140 7.3.0
(close Serial Monitor first). STATUS must show `web=off
pairingStage=3 sleepActualTargetMin=430`. Web test: game
disconnected, Serial `WEB ON` (expect `Web Bluetooth ready`), open
`web-bluetooth.html` in Android Chrome (HTTPS) or desktop Chrome,
connect to `Pokemon GO Plus +`, check status, save sleep minutes,
disconnect. Then `ADV ON`, reconnect Pokemon GO: must NOT ask to
initialize. Web service has no password: trusted environment only,
`WEB OFF` or RES reboot when done.

## fix14 (2026-12-31, short tag pgp-adv7-s430-fix14)

fix13 on-device: game reconnect/sleep fine, Serial `WEB ON` prints
ready, but iOS Bluefy web page "connect" button did nothing (no
picker). Cause: page filters `requestDevice` by
`services:[9d3f0001-...]` while firmware never advertised the web
service UUID, so nothing matched. fix14: while WEB ON (game
disconnected), advertising packet is swapped to flags + web
service UUID (21/31 bytes), scan response = device name. Original
game adv/scan-response bytes are saved first and restored on
`WEB OFF` and automatically after a web session disconnects
(loop, not BLE callback), re-arming the 120 s game window; game
advertising is byte-identical when web is off. Each web use needs
a fresh Serial `WEB ON`. Page updated: services filter +
optionalServices, no-Bluetooth message, searching state, Bluefy
note. Everything else = fix13 (sleep430 adjustable, dedupe, FS
repair, LED off connected, one 16-byte settings file).

Users on fix13: download the new ZIP (slim: fix14 .ps1 + README +
upgrade cpp + html), unzip to Downloads, run
`apply-advtoggle7-fix14-incremental.ps1` (backups `.bak-fix14`;
`pp_device_material.h` untouched), confirm tag
`pgp-adv7-s430-fix14`, upload Seeed XIAO nRF52840 + S140 7.3.0
(close Serial Monitor first). STATUS must show `web=off
pairingStage=3 sleepActualTargetMin=430`. Web test: game
disconnected, Serial `WEB ON` (expect `Web adv: saved game adv
bytes=...` and `Web adv: advertising web service UUID...`),
within 120 s open the NEW web-bluetooth.html in Bluefy (iOS) or
Chrome, connect, check status, save sleep minutes, disconnect
page. Serial should show game advertising restored; reconnect
Pokemon GO: must NOT ask to initialize.

## fix15 (2026-12-31, short tag pgp-adv7-s430-fix15) + web page v7

Approved layout: icon left, one-line text right; catch stats above
status; settings left-to-right; strategy ALL/NEW/OLD.

Firmware from fix14:
- WEB ON primary advertising packet = flags + web UUID128 +
  shortened name "Pokemon" (30/31 bytes); full name in scan
  response. Game adv bytes saved/restored exactly as fix14.
- Catch stats in RAM (reset on reboot): caught/fled inferred from
  button ACK / ACK timeout after a Pokemon press, spins counted at
  PokeStop press, disconnects as before. Not server-confirmed.
- Catch strategy ALL/NEW/OLD via web page or Serial
  `SET STRATEGY ALL|NEW|OLD`, persisted in the existing 16-byte
  `/web13_settings.bin` (record v2; v1 loads). Limitation: button
  runtime only identifies the registered prompt (0x0f), so NEW
  skips it; a distinct new-Pokemon payload is not yet confirmed.
  PokeStop prompts always press.
- Battery mV via PIN_VBAT/VBAT_ENABLE when defined, divider
  assumed 2.0x; implausible readings report 0 (page: unmeasured).
  Measured only on disconnected/web loop ticks, cached 5 s.
- ADV remaining seconds tracked from RecordAdvertising (120 s
  window) and sent in web status v2 (52 bytes; settings char
  8 bytes with strategy). Page v7 required for new fields.
- LED forced off every 500 ms while advertising is off and
  disconnected, so it should not stay lit into System OFF
  (sleep entry point is outside the upgrade module; unverified).

Web page v7 (`upgrade-advtoggle7/web-bluetooth.html`, same file
published to GitHub Pages): Chinese status cards, ADV countdown,
connection log, error messages, offline HTML download, dark-mode
toggle, instructions, firmware/web version, catch stats, battery,
strategy ALL/NEW/OLD. requestDevice filters services OR
namePrefix Pokemon.

Users on fix14: download the new ZIP (slim: fix15 .ps1 + README +
upgrade cpp/h + html), unzip to Downloads, run
`apply-advtoggle7-fix15-incremental.ps1` (backups `.bak-fix15`;
`pp_device_material.h` untouched), confirm tag
`pgp-adv7-s430-fix15`, upload Seeed XIAO nRF52840 + S140 7.3.0
(close Serial Monitor first). STATUS must show `web=off
sleepActualTargetMin=430 strategy=ALL`. Web test: game
disconnected, Serial `WEB ON` (expect `Web adv: advertising
name+web UUID...`), within 120 s open page v7 in Bluefy (iOS) or
Chrome, connect, check stats/status/strategy, disconnect page.
Serial should show game advertising restored; reconnect Pokemon
GO and verify normal reconnect, stats increment, and LED off in
deep sleep. None of fix15 is on-device verified yet.

## fix16 (2026-12-31, short tag pgp-adv7-s430-fix16) + web page v9

Only two changes from fix15:

- WEB ON advertising restored to the fix14 packet: flags + web
  service UUID (`Bluefruit.Advertising.addService(gWebService)`,
  21/31 bytes), device name in scan response. The fix15
  hand-built name+UUID primary packet was not discovered by
  computer Chrome (acceptAllDevices page v8 also found nothing).
  Game adv bytes saved/restored exactly as fix14/fix15; catch
  stats/strategy/battery/ADV countdown/LED behavior unchanged.
- Stats reset: web page v9 "↺ 歸零" button beside the catch-stats
  heading (web command 4) and Serial `RESET STATS` zero
  caught/fled/spins/disconnects (RAM only). Page v9 = v8
  acceptAllDevices + reset button; layout unchanged (icon left,
  one-line text, stats above status, settings left-to-right).

Users on fix15: download the new ZIP (slim: fix16 .ps1 + README +
upgrade cpp/h + html), unzip to Downloads, run
`apply-advtoggle7-fix16-incremental.ps1` (backups `.bak-fix16`;
`pp_device_material.h` untouched), confirm tag
`pgp-adv7-s430-fix16`, upload Seeed XIAO nRF52840 + S140 7.3.0
(close Serial Monitor first). Web test: game disconnected,
Serial `WEB ON` (expect `Web adv: advertising web service
UUID...`), within 120 s open page v9 in Chrome/Bluefy, connect,
press stats reset, disconnect. Serial should show game
advertising restored; reconnect Pokemon GO. Not yet on-device
verified.

## fix17 (2027-01-01, short tag pgp-adv7-s430-fix17) + web page v11

Diagnosis: fix16 WEB ON packet bytes were identical to fix14
(flags + web UUID128, name in scan response), yet computer Chrome
with the service-filter page (v10) still did not find the board.
fix14 was only ever verified with an acceptAllDevices local page,
so the service UUID matching was never actually proven; the
advertising type/interval/fast-timeout inherited from the game
configuration, and unchecked addService/start return values, were
the remaining suspects. fix15 hand-built packet and fix16 restore
both left those inherited parameters untouched.

fix17 changes only WEB ON advertising setup:
- Explicit connectable+scannable undirected type
  (`BLE_GAP_ADV_TYPE_CONNECTABLE_SCANNABLE_UNDIRECTED`).
- Interval forced to 32/32 units (20 ms fast and slow) and fast
  timeout 120 s, covering the whole WEB ON window.
- `restartOnDisconnect(false)` during web advertising.
- addFlags/addService/addName/start return values checked and
  logged: `Web adv: flags=ok service=ok name=ok start=ok
  advBytes=21 scanBytes=19`. Any FAIL aborts WEB ON and restores
  game advertising.
- Battery ADC measurement paused while web advertising is active
  (the only loop work fix15 added near advertising).
- Game adv bytes save/restore, stats/strategy/reset, sleep 7h10,
  pairing behavior unchanged from fix16. After web disconnect the
  game packet is restored and `start_advertising()` reconfigures
  game advertising as before.

Page v11: requestDevice filters services OR namePrefix Pokemon,
all v9/v10 text cleaned (header, searching state, offline
filename pgp-web-v11.html).

Users on fix16: download the new ZIP (slim: fix17 .ps1 + README +
upgrade-advtoggle7 cpp/h/html), unzip to Downloads, run
`apply-advtoggle7-fix17-incremental.ps1` (backups `.bak-fix17`;
`pp_device_material.h` untouched), confirm build tag
`pgp-adv7-s430-fix17`, upload Seeed XIAO nRF52840 + S140 7.3.0.
Test: game disconnected, Serial `WEB ON`, expect the Web adv
flags/service/name/start line all ok with advBytes=21
scanBytes=19, then within 120 s connect from page v11 in
Chrome/Bluefy. Not yet on-device verified.

## fix18 (2027-01-01, short tag pgp-adv7-s430-fix18)

fix17 on-device: `flags=ok service=ok name=ok start=FAIL
advBytes=21 scanBytes=19`, game advertising restored. Units
checked against Bluefruit API: setInterval is 0.625 ms units,
setFastTimeout/start are seconds (start 0 = forever), so
32/32 + 120 was not a unit error. fix18 uses Bluefruit
defaults setInterval(32,244) + setFastTimeout(30), delays
20 ms after stop, and retries start(120) once after 50 ms,
logging `Web adv: start retry=ok/FAIL`. Everything else
unchanged. Not yet on-device verified.

## fix19 (2027-01-01, short tag pgp-adv7-s430-fix19)

fix18 on-device: `Web adv: start retry=FAIL`,
`flags=ok service=ok name=ok start=FAIL advBytes=21
scanBytes=19`, game advertising restored. So
`Bluefruit.Advertising.start()` fails inside
`sd_ble_gap_adv_set_configure`/`sd_ble_gap_adv_start` and hides
the SoftDevice error code. Type/interval/fast-timeout were
already forced to Bluefruit defaults in fix17/18; the remaining
inherited `_adv_param` fields are filter_policy/whitelist,
primary/secondary PHY, channel mask, and peer address.
`restartOnDisconnect` is only a library flag and cannot fail
start. Appending the web UUID128 to the game packet is not
possible: game adv is 28/31 bytes, UUID128 needs 18.

fix19 keeps the identical packet bytes (flags + web UUID128,
name in scan response, built with Bluefruit helpers) but
configures/starts web advertising directly on the SoftDevice:
`sd_ble_gap_adv_set_configure` + `sd_ble_gap_adv_start` with
clean params (connectable+scannable undirected,
`BLE_GAP_ADV_FP_ANY` = no whitelist filter, 1M PHY, all
channels, no peer address, interval 32 = 20 ms, duration
12000 = 120 s so the SD stops web advertising by itself).
It tries adv set handle 0 (Bluefruit's set) first, then a fresh
set (`BLE_GAP_ADV_SET_HANDLE_NOT_SET`), logging
`Web adv: sd attempt=N handle=H cfgErr=0x.. startErr=0x..`
either way; Bluefruit `start(120)` remains as last-resort
fallback. Bluefruit Advertising params are no longer touched
for web adv (no setType/setInterval/setFastTimeout/
restartOnDisconnect), so game advertising config stays exactly
as `ppStartAdvertising` set it. Restore (WEB OFF / web
disconnect / failure) stops the SD adv set via
`sd_ble_gap_adv_stop` (logged) before re-arming game
advertising through the normal callback. Stats/strategy/
battery/sleep 7h10/pairing unchanged; page v11 unchanged.

Users on fix18: download the new ZIP (slim: fix19 .ps1 +
README + upgrade-advtoggle7 cpp/h/html), unzip to Downloads,
run `apply-advtoggle7-fix19-incremental.ps1` (backups
`.bak-fix19`; `pp_device_material.h` untouched), confirm build
tag `pgp-adv7-s430-fix19`, upload Seeed XIAO nRF52840 +
S140 7.3.0. Test: game disconnected, Serial `WEB ON`, expect
`Web adv: sd attempt=0 handle=0 cfgErr=0x0 startErr=0x0` then
flags/service/name/start ok, advBytes=21 scanBytes=19; within
120 s connect from page v11 in Chrome/Bluefy, check
status/stats, disconnect, confirm game advertising restored
and Pokemon GO reconnects. If cfgErr/startErr is non-zero,
paste the `Web adv: sd ...` lines: the error code identifies
the rejected parameter. Not yet on-device verified; Arduino
compile of the direct SD calls (`ble_gap.h` types) also
unverified.

## fix20 (2027-01-01, short tag pgp-adv7-s430-fix20)

fix19 on-device: computer/Android web connect OK; iOS Bluetooth
Browser connected but page reported `NotFoundError unknown service
9d3f0001-...`. Cause: web GATT was registered only after Serial
`WEB ON`, so iOS cached the earlier game-only GATT topology and did
not rediscover the late-added service (no Service Changed
indication). fix20 registers the web service at boot in
`ppUpgradeSetupServices()` for a stable topology; writes remain
gated until `WEB ON` (`gWebEnabled`), advertising swap unchanged.
Tradeoff: web characteristics are readable whenever connected;
settings/command writes still require WEB ON. First iOS connect
after flashing may still hit the old cache: forget the device in
iOS Bluetooth settings / toggle Bluetooth once, then retry.
Not yet on-device verified.

## fix21 (pgp-adv7-s430-fix21)

- RES once: game advertising 120 s; if no connection, web
  advertising 120 s; then all advertising off until next RES.
  No computer/Serial WEB ON needed (Serial WEB ON still works).
- Game connection cancels the web window for that boot.
- Web session is marked on connect, so a read-only web session
  disconnect preserves pairing instead of resetting to virgin
  (fix20 bug: session was only marked on write).
- After web disconnect advertising stays off; press RES for game.
- Unverified on device. Fresh game auth may still need app-side
  unpair/initialize once if phone/board pairing state mismatch.
