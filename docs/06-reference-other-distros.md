# Reference: AlmaLinux and Kubuntu tweaks

Before changing Arch, the other installed distributions were mounted
read-only and inspected. Neither was modified.

## AlmaLinux (`/dev/sda6`)

AlmaLinux had the most complete desktop tuning and was the primary reference.

| Area | AlmaLinux setting | Mirrored to Arch? |
| --- | --- | --- |
| sysctl | `vm.swappiness=10`, `vm.vfs_cache_pressure=50` at reference time; Alma itself moved to zram tuning (`swappiness=80`, doc 11) on 2026-12-09 | Yes (values then superseded on Alma) |
| KWin | `[Compositing] Enabled=false` | Yes |
| KWin effects | 25 visual effects disabled | Yes (same 25 effects) |
| `sonic-win` | `Environment=KWIN_COMPOSE=N` drop-in | Yes |
| Baloo | Indexing disabled; `kde-baloo.service` masked | Yes |
| Qt environment | Accessibility/debug logging off | Yes |
| User units | Geoclue demo agent and OBEX masked | Yes |
| Kernel cmdline | The same three crash-fix parameters | Already present on Arch |

## Kubuntu (`/dev/sda2`)

Kubuntu had **no sysctl tuning**, no zram, no earlyoom, and no
tuned/ananicy/preload. Its useful changes were KDE-level.

| Area | Kubuntu setting | Mirrored to Arch? |
| --- | --- | --- |
| KWin | `[Compositing] Enabled=false` | Already done |
| Baloo | Indexing disabled + `node_modules`, `.git`, `__pycache__`, `CMakeFiles`, `core-dumps`, `lost+found` excludes | Yes (excludes added) |
| KDE | `AnimationDurationFactor=0`, `SmoothScroll=false` | `AnimationDurationFactor` already `0`; `SmoothScroll=false` added |
| KDE modules | `device_automounter` and `browserintegrationreminder` autoload off | `device_automounter` already off; reminder added |
| Screen locker | `Autolock=false`, `Timeout=0` | **No** — security tradeoff |
| Power | display never off, auto-suspend disabled | **No** — increases power use |
| ModemManager | masked | Yes |
| `thermald` | enabled | **No** — no thermal zones on this board; CPU model unsupported |
| `power-profiles-daemon` | enabled | **No** — no `cpufreq` interface |

### Why Kubuntu is not a "lighter" reference

Kubuntu actually enables more background services than Arch, including
`sysstat`, `rsyslog`, `unattended-upgrades`, apt-daily timers, `smartmontools`,
`lm-sensors`, and `ufw`. Those are distribution defaults, not performance
optimizations. Only its KDE-level settings were useful here.

## Kubuntu's accessibility setting

Kubuntu ships:

```ini
QT_ACCESSIBILITY=1
```

That is the opposite of the Alma-derived Arch tweak (`QT_ACCESSIBILITY=0`).
The Arch setting is a small responsiveness optimization, but it disables the
Qt accessibility bus. Revert it if accessibility tooling is needed.
