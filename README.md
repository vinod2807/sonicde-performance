# SonicDE Performance & Stability Notes

Documented performance, background-service, and stability changes applied to a
SonicDE (KDE Plasma) desktop on Linux.

> **Hardware-specific.** These settings were tuned for the machine described
> below. Do not copy them blindly to another system. Disabling compositing,
> Bluetooth, or `systemd-networkd` can be wrong on different hardware.

## Machine

| Item | Value |
| --- | --- |
| OS | AlmaLinux 10.3 (primary since 2026-12; docs 01–10 were written from the Arch install on this machine) |
| Kernel | 6.12.0-264.el10_3 (AlmaLinux) |
| Desktop | SonicDE (KDE Plasma-based), X11 |
| CPU | Intel Core i5-650, 2 cores / 4 threads, 3.20 GHz (Clarkdale, model 37) |
| GPU | Intel Core Processor Integrated Graphics (`i915`) |
| RAM / swap | 7.7 GiB / 8 GiB HDD swap + 4 GiB zram (Alma) |
| Root disk | WD2500JS HDD (Alma `/dev/sda6`); 238 GB SSD (`sdb`) holds Windows + old Mint, not used for Alma root |
| Session | `XDG_SESSION_TYPE=x11`, `XDG_CURRENT_DESKTOP=SonicDE:KDE` |

This platform exposes **no `cpufreq` interface** and **no ACPI thermal zones**,
and the machine has **no Bluetooth or WWAN hardware**. That rules out several
common tuning steps (`thermald`, `power-profiles-daemon`, governor changes, and
Bluetooth/WWAN power saving).

## What changed

| # | Area | Change | Main benefit |
| --- | --- | --- | --- |
| 1 | Kernel cmdline | `intel_idle.max_cstate=1`<br>`snd_hda_intel.power_save=0`<br>`snd_hda_intel.power_save_controller=0` | Stops deep C-state / HDA power-saving hangs |
| 2 | sysctl | `vm.swappiness=10`<br>`vm.vfs_cache_pressure=50` (Arch); Alma superseded by zram tuning in doc 11 (`swappiness=80`, `page-cluster=0`, gentler dirty writeback) | Keeps desktop data cached; avoids early swap |
| 3 | KWin | Compositing off, 25 visual effects off, `KWIN_COMPOSE=N` | Lower GPU/CPU work and fewer animations |
| 4 | Qt/KDE env | Accessibility bus and debug logging off | Less D-Bus chatter and log I/O |
| 5 | Baloo | Indexing off, user service masked, excludes added; `plasma-baloorunner` masked on Alma | No background file indexer |
| 6 | User units | Geoclue demo agent and OBEX masked | Removes unused session services |
| 7 | System services | networkd, wait-online, homed, Bluetooth disabled | Faster boot; fewer daemons |
| 8 | KDE modules | Browser-integration reminder off; ModemManager masked | Removes a nag and an unused daemon |
| 9 | Secret Service | GNOME Keyring replaces `ksecretd` as `org.freedesktop.secrets` provider; login keyring created | ZapFast archive key saves/unlocks under autologin |
| 10 | Fonts | Microsoft Office fonts installed per-user (private source, not in this repo); Noto Indic + color emoji packages; per-user fontconfig fallback rules | Correct rendering for Office documents, Indic scripts, and emoji |
| 11 | LocalSend | Software renderer enabled via the app's render-check fallback (`software_rendering` marker) | Fixes launch abort (libepoxy/GL context) on this GPU/session |
| 12 | Alma HDD tuning | zram (4G lz4), BFQ HDD scheduler, `noatime`, tmpfs `/tmp`+`~/.cache`, journal cap, dirty-writeback tuning | Faster, smoother HDD desktop without moving to the SSD |
| 13 | Alma services | `sssd` disabled; `accounts-daemon`/`colord`/`fwupd` boot-trimmed; `cups.socket` enabled + `cups.service` disabled (required) | Less boot/runtime clutter, printing unchanged |
| 14 | earlyoom | Fedora-default thresholds, Sonic session processes avoided | Clean victim choice instead of whole-desktop stalls |
| 15 | App preload warmer | Custom idle warmer (stock `preload` package unavailable on EL10) | Warm app libraries in idle time |
| 16 | Panel widget packages | weather/vault/dwell-clicker/camera-indicator disabled system-wide (quarantined) | Tray fork re-adds them from config; packages removed instead |
| 17 | VLC audio (Ubuntu) | `qt-max-volume=300` and `gain=3.000000` in `~/.config/vlc/vlcrc` | Standalone VLC slider to 300% with fixed 3× gain (Kasts unaffected, doc 12) |
| 18 | Ubuntu 24.04 anti-freeze (2026-12-30) | `earlyoom`, user-slice + CUPS memory/IO limits, SysRq 244, sysctl dirty/page-cluster tuning, root `noatime`, `ananicy-cpp` | Prevents RAM/swap-thrash freezes on old 8GB HDD PC; keeps UI responsive during heavy PDF printing |
| 19 | Kubuntu Xorg (ILK) | `modesetting` driver with `AccelMethod "none"` in `/etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf` | Avoids Xorg hang during glamor init; no 3D acceleration, stable on ILK hardware (doc 14) |

Detailed pages:

- [Kernel crash fixes](docs/01-kernel-crash-fixes.md)
- [sysctl tuning](docs/02-sysctl.md)
- [KWin compositing and effects](docs/03-kwin-compositing.md)
- [Baloo, Qt environment, and KDE modules](docs/04-baloo-qt-kded.md)
- [System services](docs/05-system-services.md)
- [Reference: AlmaLinux and Kubuntu tweaks](docs/06-reference-other-distros.md)
- [Verification and rollback](docs/07-verification-rollback.md)
- [ZapFast keyring fix under autologin](docs/08-zapfast-keyring-autologin.md)
- [Fonts: Office, Indic, and emoji](docs/09-fonts.md)
- [LocalSend crash fix: software renderer fallback](docs/10-localsend-software-renderer.md)
- [AlmaLinux HDD tuning](docs/11-almalinux-hdd-tuning.md)
- [VLC volume boost to 300%](docs/12-vlc-volume-300.md)
- [Ubuntu 24.04 anti-freeze / performance hardening](docs/13-ubuntu2404-anti-freeze.md)
- [Kubuntu Xorg: disable glamor on Intel ILK](docs/14-kubuntu-xorg-no-glamor.md)

## Current verified state

```text
vm.swappiness = 80        # Alma (zram-fronted, doc 11); Arch doc 02 = 10
vm.vfs_cache_pressure = 50
vm.page-cluster = 0, vm.dirty_background_ratio = 5,
vm.dirty_ratio = 10, vm.dirty_expire_centisecs = 500,
vm.dirty_writeback_centisecs = 100   # Alma only

KWin compositing: active=false, type=none
kde-baloo.service: masked, inactive
plasma-baloorunner.service (Alma): masked, inactive

systemd-networkd.service:              disabled, inactive   (Arch)
systemd-networkd.socket:               disabled, inactive   (Arch)
systemd-networkd-wait-online.service:  disabled, inactive   (Arch)
NetworkManager-wait-online.service:    disabled, inactive
systemd-homed.service:                 disabled, inactive   (Arch)
systemd-homed-activate.service:        disabled, inactive   (Arch)
bluetooth.service:                     disabled, inactive
ModemManager.service:                  masked,   inactive   (Arch)

NetworkManager and soniclogin remain enabled and active on both distros.

AlmaLinux divergences (EL10): systemd-networkd*, systemd-homed*,
ModemManager and systemd-resolved units are not shipped (NetworkManager
provides networking/DNS); sshd, ecbd and avahi-daemon are disabled;
sssd.service and accounts-daemon.service are disabled; colord/fwupd are
inactive static (D-Bus-activated) units; cups.socket is enabled with
cups.service disabled (socket-activated — required state, doc 11 §6);
zram-swap, earlyoom and app-preload.timer are enabled/active.

VLC (Ubuntu install only, doc 12): qt-max-volume=300, gain=3.000000
in ~/.config/vlc/vlcrc; Kasts left stock (its 100% QML slider cap is
unaffected by vlcrc — see doc 12).

Kubuntu 24.04 (/dev/sda3, doc 14): Xorg modesetting glamor disabled via
/etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf (root:root, 644);
effective on next boot.
```

`systemctl --failed` reports **0 loaded units**.

Run `scripts/verify.sh` to print the same checks on the live system.

## Repository layout

```text
.
├── README.md
├── docs/
│   ├── 01-kernel-crash-fixes.md
│   ├── 02-sysctl.md
│   ├── 03-kwin-compositing.md
│   ├── 04-baloo-qt-kded.md
│   ├── 05-system-services.md
│   ├── 06-reference-other-distros.md
│   ├── 07-verification-rollback.md
│   ├── 08-zapfast-keyring-autologin.md
│   ├── 09-fonts.md
│   ├── 10-localsend-software-renderer.md
│   ├── 11-almalinux-hdd-tuning.md
│   ├── 12-vlc-volume-300.md
│   ├── 13-ubuntu2404-anti-freeze.md
│   └── 14-kubuntu-xorg-no-glamor.md
├── files/
│   ├── etc/ (grub snippet, sysctl, systemd units incl. zram/earlyoom/tmp.mount
│   │         override, udev BFQ rule, journald cap, fstab snippet,
│   │         X11/xorg.conf.d no-glamor conf for Kubuntu, doc 14)
│   ├── home/.config/ (incl. vlc/vlcrc.snippet, doc 12), home/.local/bin/,
│   │   home/.mozilla/ (snippets)
│   ├── opt/disabled-plasmoids.txt (quarantine manifest, doc 11 §12)
│   └── usr/local/sbin/ (zram + app-preload scripts)
└── scripts/verify.sh
```

## Tradeoffs

- **Compositing is off.** KWin effects, the Overview/window-view hot corners,
  and compositor-based animations no longer work. This is the same tradeoff
  used on the reference AlmaLinux install.
- **Baloo is off.** File-content search in KRunner/Dolphin is unavailable.
- **Accessibility env vars are off.** Screen readers and other accessibility
  tooling that relies on the Qt accessibility bus will not work unless the
  environment file is removed.
- **Bluetooth and WWAN support are off.** Neither device exists on this machine.
- **`network-online.target` starts earlier.** Services that require a working
  network at start must handle retries themselves.
- **Secret Service provider changed.** GNOME Keyring now provides
  `org.freedesktop.secrets` instead of KDE's `ksecretd` (disabled). With a
  non-blank keyring password, autologin (`pam_permit`) cannot unlock it at
  boot, so the first secret-using app per session prompts once to unlock.
  See [docs/08-zapfast-keyring-autologin.md](docs/08-zapfast-keyring-autologin.md).
- **LocalSend uses the software renderer.** Its GL path aborts on this
  GPU/session, so the app's fallback is left enabled (higher CPU for its
  window). See
  [docs/10-localsend-software-renderer.md](docs/10-localsend-software-renderer.md).
- **VLC volume is boosted (Ubuntu).** `gain=3.0` applies on top of the
  slider (300% slider × 3 ≈ 900% potential), so loud sources clip at high
  slider positions; use a lower slider position for loud material. Kasts
  is unaffected and remains capped at 100% by its own QML slider. See
  [docs/12-vlc-volume-300.md](docs/12-vlc-volume-300.md).
- **No 3D acceleration on the Kubuntu 24.04 install.** Xorg's `modesetting`
  driver runs with glamor disabled (`AccelMethod "none"`) to avoid an init
  hang on Intel ILK graphics, so 2D rendering is unaccelerated and OpenGL/3D
  apps use software rendering (or fail to start). See
  [docs/14-kubuntu-xorg-no-glamor.md](docs/14-kubuntu-xorg-no-glamor.md).

- **`/tmp` and `~/.cache` are tmpfs on Alma.** Both are cleared at reboot;
  cache contents do not persist across boots (by design for a cache).
- **zram before HDD swap (Alma).** Idle anonymous pages compress into RAM
  first (lz4, chosen for this old CPU); the HDD swap remains as overflow.
- **earlyoom may kill a Firefox content process** under genuine memory
  pressure (by design — preferable to a whole-desktop stall). Sonic session
  processes are on its avoid list.
- **Widget plasmoid packages disabled system-wide (Alma).** weather, vault,
  dwell-clicker and camera-indicator were removed from
  `/usr/lib64/qt6/plugins/plasma/applets/` to quarantine because the tray
  fork re-adds them from config on every start. A `dnf` update to the owning
  packages may restore them; see doc 11 §12.

## What was intentionally not changed

- `thermald` and `power-profiles-daemon`: no thermal zones / no `cpufreq`
  interface on this board.
- CPU governor: no governor is exposed; the CPU runs at a fixed 3.20 GHz.
- ananicy, tuned: not present. (zram and earlyoom were added on AlmaLinux
  in Dec 2026, and `preload` was replaced by a custom idle warmer — see
  doc 11; the stock `preload` package is unavailable on EL10.)
- Printing/scanner discovery: `cups`, `ecbd`, and `avahi-daemon` were kept
  on Arch because printers are configured. On Alma, `cups.socket` is enabled
  with `cups.service` disabled (required socket-activated state) and
  `ecbd`/`avahi-daemon` are disabled at the owner's instruction; CUPS
  printing works regardless.
- Networking and DNS: `NetworkManager` and `systemd-resolved` were kept; DNS
  and connectivity were verified after `systemd-networkd` was disabled.

## No controlled benchmark

Userspace boot was about **21.3 s** before these changes (`systemd-analyze`
blame), but no controlled before/after boot benchmark was recorded. Treat
boot-time improvements as expected, not measured. On AlmaLinux (HDD root)
the pre-tuning measurement was 55.0 s total (33.8 s initrd, 17.5 s
userspace); no post-tuning reboot benchmark has been recorded yet.

## Related stability work

The kernel crash flags and the crash snapshot timer were already in place when
these performance notes were written; they are included for completeness.

- Kernel crash flags: see
  [docs/01-kernel-crash-fixes.md](docs/01-kernel-crash-fixes.md)
- Crash snapshot timer (also installed and verified on AlmaLinux,
  2026-12-09): `~/.local/bin/crash-debug-snapshot`,
  `~/.config/systemd/user/crash-debug-snapshot.{service,timer}`; logs under
  `~/.var/log/crash-debug-*`. Runs once per minute with `Nice=10` and idle I/O.
- `ensudo` / `dissudo` shell aliases and the passwordless sudo drop-in are
  convenience helpers, not performance changes. On Alma the drop-in is
  `/etc/sudoers.d/passwordless-sudo` (present); the aliases themselves
  have not been ported yet — their definitions are in the Arch
  `~/.bashrc` and a port must adapt the drop-in filename.

## Applying these changes

Each document contains the exact commands and the matching config file under
`files/`. There is intentionally **no one-shot apply script**, because several
changes are tied to this hardware and desktop session.

Before changing anything, back up the user config:

```bash
BK="$HOME/.config/sonicde-performance-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cp -a ~/.config/{kwinrc,baloofilerc,kdeglobals,kded5rc} "$BK"/ 2>/dev/null || true
cp -a ~/.config/environment.d "$BK"/ 2>/dev/null || true
cp -a ~/.config/systemd/user "$BK"/ 2>/dev/null || true
sudo cp -a /etc/sysctl.d/99-sonicde-performance.conf /etc/fstab "$BK"/ 2>/dev/null || true
sysctl vm.swappiness vm.vfs_cache_pressure > "$BK/sysctl-before.txt"
```

Rollback instructions are in
[docs/07-verification-rollback.md](docs/07-verification-rollback.md).
