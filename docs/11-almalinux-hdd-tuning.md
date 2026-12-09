# AlmaLinux HDD tuning (2026-12-09)

On 2026-12-09 the AlmaLinux 10.3 install on this machine (same i5-650 hardware
as the Arch install documented in docs 01–10) received a further tuning pass,
and the repo-vs-machine audit was closed out. AlmaLinux is now the primary OS
here; its root filesystem is on the old WD2500JS HDD (`/dev/sda6`, ~55 s boot
with a ~33 s initrd at audit time). The machine also has a 238 GB SSD (`sdb`:
Windows + an old Mint install) — moving AlmaLinux to it was **declined** by the
owner, so everything below is HDD-only tuning. It remains the single largest
available speedup if reconsidered.

Exact files are under `files/` mirroring their installed paths. Rollback for
every item is summarised at the end; keep a backup first:

```bash
BK="$HOME/sonicde-backup-20261209-hdd-tuning"
sudo cp -a /etc/fstab /etc/sysctl.d/99-sonicde-performance.conf "$BK"/
```

## 1. zram swap (replaces part of doc 02)

`systemd-zram-generator` is **not** available in AlmaLinux 10 / EPEL 10 repos,
so zram is set up by a small oneshot unit (the `package` in
[`files/usr/local/sbin/`](../files/usr/local/sbin/) and
[`files/etc/systemd/system/zram-swap.service`](../files/etc/systemd/system/zram-swap.service)):

- 4 GiB device, `lz4` (fast on this old CPU), `swapon --priority 100` so it
  fronts the 8 GiB HDD swap (priority −2, kept as overflow).
- Unit is `WantedBy=sysinit.target`, `RemainAfterExit=yes`.

Two kernel quirks on 6.12 made the naive script fail; both are handled in
`zram-setup.sh` and **must not be “simplified” away**:

1. `/sys/class/zram-control/hot_add` is mode `0400` (read-only) — creating a
   device via `hot_add` fails even as root. Create it by reloading the module:
   `modprobe -r zram; modprobe zram num_devices=1`.
2. `zramctl --reset` **deletes** the device entirely on this kernel. Never
   reset a fresh device before configuring it; configure directly, with a
   short retry loop (configuring immediately after `modprobe` can return
   `EBUSY` while udev is still settling).

Verified with three cold stop/start cycles of the service.

## 2. sysctl: swappiness back up, gentler writeback

Current `/etc/sysctl.d/99-sonicde-performance.conf` (see `files/`):

| Key | Arch (doc 02) | Alma now | Why |
| --- | --- | --- | --- |
| `vm.swappiness` | 10 | **80** | With zram at priority 100, swapping to compressed RAM is cheaper than evicting file cache (which forces HDD re-reads). Revert to 10 if zram is disabled. |
| `vm.vfs_cache_pressure` | 50 | 50 | unchanged |
| `vm.page-cluster` | — (3) | **0** | Single-page swap-in from zram. |
| `vm.dirty_background_ratio` | — (10) | **5** | Start writeback early, in small amounts… |
| `vm.dirty_ratio` | — (20) | **10** | …instead of stalling on a large dirty backlog (the classic HDD desktop freeze). |
| `vm.dirty_expire_centisecs` | — (3000) | **500** | |
| `vm.dirty_writeback_centisecs` | — (500) | **100** | |

Doc 02’s `swappiness=10` rationale (avoid HDD swap) is superseded on Alma by
the zram-fronted setup above; the Arch values documented there are unchanged
history.

## 3. HDD scheduler: BFQ (rotational devices only)

[`files/etc/udev/rules.d/60-hdd-scheduler.rules`](../files/etc/udev/rules.d/60-hdd-scheduler.rules)
sets `bfq` on any `sd*` device with `queue/rotational=1`. The SSD (`sdb`,
rotational=0) keeps `mq-deadline`. BFQ’s interactive latency suits a desktop
on spinning disk better than the default `mq-deadline`. Verify:
`cat /sys/block/sda/queue/scheduler` → `none mq-deadline kyber [bfq]`.

## 4. `noatime` root, tmpfs `/tmp` and `~/.cache`

- `/` changed to `defaults,noatime` in fstab (snippet:
  [`files/etc/fstab.snippet`](../files/etc/fstab.snippet)) and remounted live.
- `/tmp`: systemd’s `tmp.mount` unit **enabled** with a drop-in capping it at
  2G (stock unit would allow 50% of RAM):
  [`files/etc/systemd/system/tmp.mount.d/override.conf`](../files/etc/systemd/system/tmp.mount.d/override.conf).
- `~/.cache`: fstab tmpfs line, 1G cap, `context=system_u:object_r:user_home_t:s0`
  (tested: files created on such a mount are writable by the unconfined user
  session and get the home label).

**Never live-mount tmpfs over a running `/tmp` or `~/.cache`** — it hides
files that running processes (e.g. screen-locker sockets in `/tmp`) still
address by path. Both take effect at the next boot only. Tradeoff: both are
cleared at reboot (cache semantics; first launch after boot reads the HDD
binaries either way).

## 5. Journal cap

[`files/etc/systemd/journald.conf.d/10-performance.conf`](../files/etc/systemd/journald.conf.d/10-performance.conf):
`SystemMaxUse=100M`, `RuntimeMaxUse=50M`, `MaxRetentionSec=7day`. Storage stays
persistent (the crash-snapshot timer in doc 01 reads the journal).

## 6. Services trimmed on Alma (and one explicit requirement)

- `sssd.service` **disabled** (Alma-only; `sssd-kcm.socket` kept). There is no
  domain config (`authselect` profile is `local`) and the service was inactive
  (“condition unmet”). Restore: `sudo systemctl enable --now sssd.service`.
- `accounts-daemon.service` **disabled**. Not required for login/session:
  PAM + `systemd-logind` authenticate, and neither `soniclogin` nor its
  greeter/helper references `org.freedesktop.Accounts` (checked in the
  binaries). It remains D-Bus-activatable on demand.
- `colord.service`, `fwupd.service`: stopped. Both are D-Bus-activated
  *static* units (no boot start to disable); `systemctl is-enabled` reports
  `static`, which is the correct end state — they still activate on demand.
- **CUPS requirement (do not change): `cups.socket` enabled,
  `cups.service` disabled.** On Alma the service unit is preset-disabled and
  socket-activated; that is the intended state, verified with
  `systemctl is-enabled cups.socket cups.service` → `enabled` / `disabled`.
- `ecbd.service` and `avahi-daemon.service` were briefly enabled during the
  audit to match doc 05, then **reverted to disabled at the owner’s
  instruction** (printing via CUPS works without them; the two configured
  printers are `EPSON_L3260` and `KONICA_MINOLTA_206`).
- `smartd`, `chronyd`, `nix-daemon` (socket), topgrade timers: kept.

## 7. Firefox (`user.js`)

[`files/home/.mozilla/firefox/user.js.snippet`](../files/home/.mozilla/firefox/user.js.snippet),
copied into the active profile as `user.js`, then Firefox restarted:

- `dom.ipc.processCount=3` (was 10+ content processes on a 2-core/4-thread,
  8 GiB box — a major RAM consumer);
- `browser.sessionstore.interval=60000` (default 15 s writes session files to
  the HDD);
- `browser.tabs.unloadOnLowMemory=true`.

## 8. Baloo runner masked

Indexing was already off and `kde-baloo.service` masked, but
`plasma-baloorunner.service` (static) still ran a ~53 MB daemon serving the
dead file-search backend. Now masked + stopped:

```bash
systemctl --user mask plasma-baloorunner.service
systemctl --user stop plasma-baloorunner.service
```

## 9. earlyoom

Installed from Alma repos (`earlyoom-1.9.0`), using the shipped
Fedora-workstation defaults (SIGTERM at ≤4% available RAM / ≤10% free swap,
SIGKILL at ≤2% / ≤5%, preferring Firefox `Web Content` processes). One local
change in [`files/etc/default/earlyoom`](../files/etc/default/earlyoom): the
avoid-regex additionally protects `sonicshell|sonic-win|startplasma-x11`,
which the stock list (upstream session names only) does not cover.

## 10. Dolphin preview size limit

[`files/home/.config/kiorc.snippet`](../files/home/.config/kiorc.snippet) —
`[Preview] MaximumLocalFileSize=5`, `MaximumRemoteFileSize=5` (MiB). Files
over 5 MiB (most videos) no longer generate thumbnails/previews, avoiding HDD
reads when browsing folders. Small files still preview.

## 11. App preload warmer (preload package unavailable)

The `preload` package is retired upstream and absent from Alma 10/EPEL 10, so
an equivalent idle warmer is installed instead
([`app-preload.sh`](../files/usr/local/sbin/app-preload.sh),
`app-preload.service`/`.timer`):

- Reads shared libraries (via `ldd`, plus the binaries) of Firefox
  (`~/opt/firefox/firefox-bin`), Dolphin, and Konsole into the page cache.
- Guards: runs only when 1-minute load < 2.0 and available RAM > 2 GiB.
- Runs nice 19 with idle I/O class; timer: 3 min after boot, then every
  15 min ± 2 min.
- Limitation vs. real preload: fixed app list, no learning from app exits.
  The benefit is re-warming after cache eviction/boot, not first-launch.

## 12. Panel widget packages disabled (weather/vault/dwell-clicker/camera)

Config-only removal of these system-tray applets **does not persist** on this
SonicDE tray fork: over two stop/edit/start cycles the tray re-created their
applet instances and re-appended their names to `extraItems`/`knownItems`
(its catalogue union), ignoring both list removal and `hiddenItems`.
`brightness`/`printmanager` instances were unaffected.

At the owner’s request the packages themselves are disabled system-wide by
moving them out of the Plasma search path to
`/opt/disabled-plasmoids-20261209/` (manifest:
[`files/opt/disabled-plasmoids.txt`](../files/opt/disabled-plasmoids.txt)):

- `org.kde.plasma.weather.so`, `org.kde.plasma.vault.so`,
  `org.kde.plasma.dwellclicker.so`, `org.kde.plasma.cameraindicator.so`
  from `/usr/lib64/qt6/plugins/plasma/applets/`
- `org.kde.plasma.vault/` package dir from `/usr/share/plasma/plasmoids/`

The tray config was then cleaned (blocks dropped, lists without the four,
`hiddenItems` keeps their names inertly). `brightness` and `printmanager`
packages and list entries are untouched. Verified settled 20 s+ after shell
restart: no blocks, no list re-append, shell active with 0 restarts.

Caveats: `dnf` updates to the owning packages may restore the `.so` files —
re-run the moves if the widgets reappear. The tray also drops *instances* of
brightness/battery/media-controller when it detects no applicable hardware
(desktop monitor/power state); that is its own hide-when-unavailable logic,
pre-dating this change, and not caused by the package moves.

## 13. Audit fixes applied on Alma (repo items that were missing)

Closed during the 2026-12-09 audit of docs 01–10 against the live Alma system:

- `~/.config/fontconfig/fonts.conf` installed from `files/` (emoji now
  resolves to Noto Color Emoji instead of DejaVu); `google-noto-sans-malayalam-fonts`
  installed (Malayalam now resolves to Noto Sans Malayalam). Office fonts live
  at `/usr/share/fonts/office-fonts/` on Alma (system-wide), not the Arch
  per-user path — `fc-match Calibri` etc. resolve either way.
- Baloo `exclude filters` added to `baloofilerc` (doc 04 file).
- `SmoothScroll=false` added to `kdeglobals` `[KDE]`.
- `browserintegrationreminder` `autoload=false` added to `kded6rc` and
  `kded5rc` (doc 04).
- Crash-debug-snapshot timer (doc 01 `files/`) installed, enabled, and
  verified writing `~/.var/log/crash-debug-*` on Alma.

## 14. Alma vs Arch divergences (deliberate or distribution-inherent)

| Area | Arch (docs 01–10) | AlmaLinux 10 | Note |
| --- | --- | --- | --- |
| Bootloader params | GRUB snippet | BLS entries `/boot/loader/entries/*.conf` | Same 3 params in every entry (verified) |
| networkd / homed / ModemManager | disabled/masked | units **not shipped** on EL10 | Equivalent end state |
| DNS | `systemd-resolved` kept | resolved absent; NetworkManager DNS | EL10 equivalent |
| CUPS | service kept | **socket enabled, service disabled** | Required state, see §6 |
| `sshd` | kept enabled | disabled, left as-is | Security decision, owner’s |
| `ecbd`/`avahi` | kept for printers | disabled (reverted at owner’s request) | §6 |
| ZapFast keyring (doc 08) | gnome-keyring provider | **not applied** — `ksecretd` works here (0 unlock errors in `zapfast.log`); no gnome-keyring, `Default Wallet` unset | Fix remains Arch-autologin-specific |
| LocalSend (doc 10) | pacman package | `localsend_app` 1.19.0 rpm; marker present | Same fix, Alma packaging |
| `qdbus6` | present | **absent** | `verify.sh` now falls back to `busctl` |
| sudo drop-in | `90-<user>-nopasswd` (via `ensudo`) | `passwordless-sudo` exists; `ensudo`/`dissudo` aliases **not yet ported** | Definitions recovered from Arch `~/.bashrc`; port must adapt the filename |
| Fonts packages | `noto-fonts*` (pacman) | `google-noto-*-fonts` (dnf) | Same families |

Also applied that day: `dnf update` (11 packages: glib2, libzstd, GPU/linux
firmware, vlc-plugin-pipewire) — ephemeral, listed for completeness; it needed
`--refresh` (metadata was 2 days stale and a plain update reported “Nothing
to do”).

## Caveats / future reference

Consolidated warnings for anyone revisiting this machine — several of these
already bit once during the 2026-12-09 work:

- **Widget packages can come back.** `dnf` updates to the packages owning
  `org.kde.plasma.{weather,vault,dwellclicker,cameraindicator}.so` will
  restore the files into the plugin path and the tray will offer/load them
  again. `scripts/verify.sh` flags this (“PRESENT”); re-disable with the
  manifest in [`files/opt/disabled-plasmoids.txt`](../files/opt/disabled-plasmoids.txt).
  Config-only removal (appletsrc lists/`hiddenItems`) does **not** persist
  on this tray fork — it re-creates instances from its catalogue.
- **Tray hide-when-unavailable is normal.** brightness/battery/
  media-controller instances may be dropped by the tray when no applicable
  hardware/backend is present (desktop monitor, no battery, no MPRIS player
  at shell start). Their packages and list entries are kept; this is not the
  §12 disabling at work.
- **zram script quirks are load-bearing.** `/sys/class/zram-control/hot_add`
  is read-only (0400) on kernel 6.12 here, `zramctl --reset` *deletes* the
  device, and configuring right after `modprobe` can return `EBUSY`. Do not
  simplify `zram-setup.sh` without re-running cold-restart tests (§1).
- **`swappiness=80` depends on zram.** It is only correct while zram fronts
  the HDD swap at priority 100. Disabling zram without reverting swappiness
  to 10 reintroduces early HDD swap.
- **CUPS state is intentional, not a bug:** `cups.socket` enabled +
  `cups.service` disabled on Alma. Future “fixes” must not invert either.
  `colord`/`fwupd` are static D-Bus units (`is-enabled` → `static`) and
  activate on demand; `accounts-daemon`/`sssd` disabled likewise only
  stop boot-time starts.
- **tmpfs mounts are boot-activated.** `/tmp` and `~/.cache` tmpfs (and the
  Firefox `user.js`) need a reboot / Firefox restart before they do
  anything; check those states before judging them ineffective. Never
  live-mount tmpfs over a running `/tmp` — address-by-path files (locker
  sockets) break. After editing fstab, run `systemctl daemon-reload`.
- **earlyoom will kill Firefox content processes under real pressure.**
  That is its purpose here. If session process names change (upstream
  renames), extend the `--avoid` regex in `/etc/default/earlyoom`
  (`sonicshell|sonic-win|startplasma-x11` were added for SonicDE).
- **App warmer ≠ preload.** Fixed app list, no learning, only re-warms
  libraries after eviction/boot; in a long warm session it is a near no-op.
- **Left undecided on Alma:** `sshd` stays disabled (security choice) and
  the `ensudo`/`dissudo` aliases are not ported (Alma drop-in is
  `/etc/sudoers.d/passwordless-sudo`; definitions live in the Arch
  `~/.bashrc`). An `onlyoffice-desktopeditors-enterprise` obsoletes notice
  in `dnf check-update` was deliberately not acted on (edition switch,
  not an update).

## Verification (quick)

```bash
zramctl; swapon --show
cat /sys/block/sda/queue/scheduler
sysctl vm.swappiness vm.page-cluster vm.dirty_ratio vm.dirty_background_ratio
findmnt -no OPTIONS /
systemctl is-enabled tmp.mount zram-swap.service earlyoom.service app-preload.timer cups.socket
systemctl is-enabled cups.service sssd.service accounts-daemon.service
systemctl --user is-enabled plasma-baloorunner.service   # masked
ls /usr/lib64/qt6/plugins/plasma/applets/ | grep -E 'weather|vault|dwell|camera'  # empty
```

## Rollback (per item)

```bash
# zram + sysctl: disable service, restore swappiness=10 in the sysctl file, sysctl -p it
sudo systemctl disable --now zram-swap.service
# BFQ: rm the udev rule; echo mq-deadline > /sys/block/sda/queue/scheduler
# noatime/tmpfs: restore fstab backup; sudo systemctl disable tmp.mount; daemon-reload
# journal cap: rm files/etc/systemd/journald.conf.d/10-performance.conf; restart journald
# sssd / accounts-daemon / colord / fwupd: systemctl enable --now <unit>
# Firefox: delete the profile's user.js, restart Firefox
# baloorunner: systemctl --user unmask plasma-baloorunner.service
# earlyoom: systemctl disable --now earlyoom.service (config: /etc/default/earlyoom)
# Dolphin preview: remove [Preview] keys from ~/.config/kiorc
# app warmer: systemctl disable --now app-preload.timer; rm the unit files + script
# widgets: follow RESTORE in files/opt/disabled-plasmoids.txt, restart sonic-sonicshell
```

Full checklist/rollback for docs 01–10 items: [07-verification-rollback.md](07-verification-rollback.md).
