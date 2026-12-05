# SonicDE Performance & Stability Notes

Documented performance, background-service, and stability changes applied to a
SonicDE (KDE Plasma) desktop on Linux.

> **Hardware-specific.** These settings were tuned for the machine described
> below. Do not copy them blindly to another system. Disabling compositing,
> Bluetooth, or `systemd-networkd` can be wrong on different hardware.

## Machine

| Item | Value |
| --- | --- |
| OS | Arch Linux |
| Kernel | 7.3.6-arch1-2 (at time of writing) |
| Desktop | SonicDE (KDE Plasma-based), X11 |
| CPU | Intel Core i5-650, 2 cores / 4 threads, 3.20 GHz (Clarkdale, model 37) |
| GPU | Intel Core Processor Integrated Graphics (`i915`) |
| RAM / swap | 7.7 GiB / 8 GiB |
| Session | `XDG_SESSION_TYPE=x11`, `XDG_CURRENT_DESKTOP=SonicDE:KDE` |

This platform exposes **no `cpufreq` interface** and **no ACPI thermal zones**,
and the machine has **no Bluetooth or WWAN hardware**. That rules out several
common tuning steps (`thermald`, `power-profiles-daemon`, governor changes, and
Bluetooth/WWAN power saving).

## What changed

| # | Area | Change | Main benefit |
| --- | --- | --- | --- |
| 1 | Kernel cmdline | `intel_idle.max_cstate=1`<br>`snd_hda_intel.power_save=0`<br>`snd_hda_intel.power_save_controller=0` | Stops deep C-state / HDA power-saving hangs |
| 2 | sysctl | `vm.swappiness=10`<br>`vm.vfs_cache_pressure=50` | Keeps desktop data cached; avoids early swap |
| 3 | KWin | Compositing off, 25 visual effects off, `KWIN_COMPOSE=N` | Lower GPU/CPU work and fewer animations |
| 4 | Qt/KDE env | Accessibility bus and debug logging off | Less D-Bus chatter and log I/O |
| 5 | Baloo | Indexing off, user service masked, excludes added | No background file indexer |
| 6 | User units | Geoclue demo agent and OBEX masked | Removes unused session services |
| 7 | System services | networkd, wait-online, homed, Bluetooth disabled | Faster boot; fewer daemons |
| 8 | KDE modules | Browser-integration reminder off; ModemManager masked | Removes a nag and an unused daemon |
| 9 | Secret Service | GNOME Keyring replaces `ksecretd` as `org.freedesktop.secrets` provider; login keyring created | ZapFast archive key saves/unlocks under autologin |
| 10 | Fonts | Microsoft Office fonts installed per-user (private source, not in this repo); Noto Indic + color emoji packages; per-user fontconfig fallback rules | Correct rendering for Office documents, Indic scripts, and emoji |
| 11 | LocalSend | Software renderer enabled via the app's render-check fallback (`software_rendering` marker) | Fixes launch abort (libepoxy/GL context) on this GPU/session |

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

## Current verified state

```text
vm.swappiness = 10
vm.vfs_cache_pressure = 50

KWin compositing: active=false, type=none
kde-baloo.service: masked, inactive

systemd-networkd.service:              disabled, inactive
systemd-networkd.socket:               disabled, inactive
systemd-networkd-wait-online.service:  disabled, inactive
NetworkManager-wait-online.service:    disabled, inactive
systemd-homed.service:                 disabled, inactive
systemd-homed-activate.service:        disabled, inactive
bluetooth.service:                     disabled, inactive
ModemManager.service:                  masked,   inactive

NetworkManager, systemd-resolved, cups, ecbd, avahi-daemon,
sshd, and soniclogin remain enabled and active.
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
│   └── 10-localsend-software-renderer.md
├── files/
│   ├── etc/default/grub.snippet
│   ├── etc/sysctl.d/99-sonicde-performance.conf
│   └── home/.config/...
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

## What was intentionally not changed

- `thermald` and `power-profiles-daemon`: no thermal zones / no `cpufreq`
  interface on this board.
- CPU governor: no governor is exposed; the CPU runs at a fixed 3.20 GHz.
- zram, earlyoom, preload, ananicy, tuned: not present and not needed for this
  use case.
- Printing/scanner discovery: `cups`, `ecbd`, and `avahi-daemon` were kept
  because printers are configured.
- Networking and DNS: `NetworkManager` and `systemd-resolved` were kept; DNS
  and connectivity were verified after `systemd-networkd` was disabled.

## No controlled benchmark

Userspace boot was about **21.3 s** before these changes (`systemd-analyze`
blame), but no controlled before/after boot benchmark was recorded. Treat
boot-time improvements as expected, not measured.

## Related stability work

The kernel crash flags and the crash snapshot timer were already in place when
these performance notes were written; they are included for completeness.

- Kernel crash flags: see
  [docs/01-kernel-crash-fixes.md](docs/01-kernel-crash-fixes.md)
- Crash snapshot timer: `~/.local/bin/crash-debug-snapshot`,
  `~/.config/systemd/user/crash-debug-snapshot.{service,timer}`; logs under
  `~/.var/log/crash-debug-*`. Runs once per minute with `Nice=10` and idle I/O.
- `ensudo` / `dissudo` shell aliases and the passwordless sudo drop-in are
  convenience helpers, not performance changes.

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
sysctl vm.swappiness vm.vfs_cache_pressure > "$BK/sysctl-before.txt"
```

Rollback instructions are in
[docs/07-verification-rollback.md](docs/07-verification-rollback.md).
