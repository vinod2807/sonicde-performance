# Ubuntu 24.04 anti-freeze / performance hardening (old PC)

Applied on 2026-12-30 to the **Ubuntu 24.04.5 LTS (noble)** install on this PC
(`sda3`, label `UBUNTU2204`, UUID `740b7cde-8f78-473a-8d83-a418352135ba`).

## Machine / context

| Item | Value |
| --- | --- |
| OS | Ubuntu 24.04.5 LTS (noble), X11/Plasma (SonicDE) |
| Kernel | 6.8.0-163-generic |
| CPU | Intel Core i5-650, 2 cores / 4 threads (Clarkdale) |
| GPU | Intel i915 (integrated) |
| RAM / swap | 7.7 GiB RAM; 8 GiB disk swap (`/dev/sda5`) + 3.8 GiB zram (`zram0`, zstd, pri 100) |
| Root disk | WDC WD2500JS HDD (`/dev/sda`, ext4) |

This is the same old HDD machine documented elsewhere in this repo. The
symptoms addressed here: **whole-desktop freezes / hard lockups** during heavy
work (especially printing large PDFs to a USB printer). A previous boot ended
as a hard crash during Konica USB printing with no OOM/panic recorded in the
journal (abrupt stop, logs not flushed).

## What was already in place

- Kernel cmdline mitigations (carried over): `intel_idle.max_cstate=1`,
  `snd_hda_intel.power_save=0`, `snd_hda_intel.power_save_controller=0`.
- `systemd-zram-generator` zram swap (half RAM, zstd, priority 100) — better
  than the `zram-config` setup used on the Ubuntu 26.04 install on this same PC.
- `thermald` installed.
- `/etc/sysctl.d/99-sonicde-performance.conf` existed but only contained
  `vm.swappiness=10` and `vm.vfs_cache_pressure=50`.
- `kernel.sysrq=176` (Ubuntu default magic-sysrq config).

## Changes applied

### 1) sysctl VM tuning (aligned with Ubuntu 26.04 install)

Extended `/etc/sysctl.d/99-sonicde-performance.conf` (backup:
`99-sonicde-performance.conf.bak`):

```ini
vm.vfs_cache_pressure = 50
vm.swappiness = 10
vm.page-cluster = 0
vm.dirty_background_ratio = 5
vm.dirty_ratio = 10
vm.dirty_expire_centisecs = 500
vm.dirty_writeback_centisecs = 100
```

Rationale:
- `vm.page-cluster=0` is preferred with zram (avoid reading back useless
  adjacent swap pages).
- Lower dirty ratios (`5/10` vs defaults) smooth writeback on an HDD and reduce
  long I/O stalls.
- Shorter dirty expire/writeback keeps dirty data from piling up.
- `swappiness=10` + `vfs_cache_pressure=50` were already set; kept.

Applied with `sudo sysctl --system`.

### 2) `noatime` on root filesystem

`/etc/fstab` root entry changed from `defaults` to `defaults,noatime` (backup:
`/etc/fstab.bak`) and remounted immediately:

```bash
sudo mount -o remount,noatime /
```

Reduces unnecessary HDD writes/metadata churn.

### 3) `earlyoom` (prevents RAM/swap-thrash freezes)

Installed and enabled:

```bash
sudo apt-get install -y earlyoom
sudo systemctl enable --now earlyoom
```

Config (`/etc/default/earlyoom`):

```sh
EARLYOOM_ARGS="-r 60 -m 5 -s 5 --avoid '(^|/)(init|systemd|sshd|Xorg|Xwayland|kwin_wayland|kwin_x11|sddm|dbus-daemon|cupsd)$' --prefer '(^|/)(Web Content|Isolated Web Co|chrome|chromium|firefox-esr|firefox|node|python3|cc1plus|cc1|ld|java|soffice.bin)$'"
```

Policy:
- trigger at <5% free RAM and <5% free swap (SIGTERM; SIGKILL at half that);
- avoid killing core system/desktop/session services;
- prefer common memory hogs (browsers, compilers, node/python/java/libreoffice).
- runs as a lightweight daemon (earlyoom v1.7).

Why: on an 8 GiB HDD+swap machine, memory pressure can become a swap-thrash
"freeze" before the kernel OOM killer recovers the system.

### 4) SysRq emergency recovery for hard freezes

`/etc/sysctl.d/99-hardfreeze-recovery.conf`:

```ini
# Allow emergency recovery on hard freezes (REISUB / OOM-kill via SysRq).
# 244 = 16(sync) + 32(remount-ro) + 64(term/kill/oom) + 4(unraw) + 128(reboot)
kernel.sysrq = 244
```

Replaces the default `176` (which lacked unraw/reboot). Enables emergency
`Alt+SysRq+r,e,i,s,u,b` (REISUB) and SysRq OOM/term/sync actions.

### 5) User-slice memory/swap guardrails

`/etc/systemd/system/user-.slice.d/50-limits.conf`:

```ini
[Slice]
# Conservative limits for an 8GB desktop: keep system responsive under memory pressure.
# Leaves headroom for kernel/system services; prevents swap-thrash hard freezes.
MemoryMax=70%
MemorySwapMax=40%
```

Applied with `systemctl daemon-reload`. Effective for new user sessions
(relogin) / new user-slice workloads. Leaves headroom for kernel/system
services and prevents a user workload from driving full swap thrash.

### 6) CUPS limits / lower priority (heavy PDF printing)

`/etc/systemd/system/cups.service.d/50-limits.conf`:

```ini
[Service]
# Soften impact of huge PDF rendering/rasterization on this old 8GB PC.
# MemoryHigh is a soft limit (throttles/reclaims); MemoryMax is a hard backstop.
MemoryHigh=4G
MemoryMax=6G
MemorySwapMax=2G
Nice=10
IOSchedulingClass=best-effort
IOSchedulingPriority=6
```

Applied with `systemctl daemon-reload && systemctl restart cups`.

Rationale: large PDFs can make Ghostscript/CUPS filters consume lots of CPU,
RAM and I/O while rasterizing. `MemoryHigh` throttles/reclaims before a hard
OOM; `MemoryMax/MemorySwapMax` are backstops; `Nice`/IO priority keep the
desktop responsive. **CPU can still reach 100%** — that is fine as long as the
UI is not starved; do **not** add a strict `CPUQuota` unless UI lag persists
(if needed, start modestly e.g. `CPUQuota=300%` on 4 cores).

### 7) `ananicy-cpp` automatic process priority rules

Installed by building from source (not in Ubuntu 24.04 repos):

```bash
sudo apt-get install -y git cmake build-essential g++ libsystemd-dev \
  libfmt-dev libspdlog-dev nlohmann-json3-dev
git clone --depth 1 https://gitlab.com/ananicy-cpp/ananicy-cpp.git
cmake -B build -S . -DCMAKE_BUILD_TYPE=Release -DENABLE_SYSTEMD=ON
cmake --build build -j4 --target ananicy-cpp
sudo cmake --install build --component Runtime
```

Installed CachyOS rules to `/etc/ananicy.d` from
`https://github.com/CachyOS/ananicy-rules` (`00-default`, `00-types.types`,
`00-cgroups.cgroups`, `ananicy.conf`), then:

```bash
sudo systemctl enable --now ananicy-cpp.service
```

What it does: auto-applies nice / I/O scheduling rules to known process types so
interactive desktop work stays responsive under background load (compilers,
browsers, renderers, etc.).

What it does NOT do: cap RAM (handled by earlyoom + slice/cups limits) or
prevent kernel/driver hard lockups.

## Printing-specific notes (Konica Minolta 206, USB)

- Printer is **USB** (`usb://KONICA%20MINOLTA/206?serial=A8A6041029423`), not
  IPP Everywhere. (The Epson L3260 on this network is IPP.)
- The earlier hard freeze correlated with USB `usblp` remove/re-add cycles
  during printing and left no kernel panic/OOM in logs — consistent with a
  hard lockup (possibly USB/driver/hardware path).
- The mitigations above reduce RAM/CPU/IO freeze risk but **cannot fully
  prevent a USB/driver hard lockup**.
- Practical advice: print huge PDFs in **smaller page ranges/batches**; keep
  other heavy apps closed; keep jobs serialized (one at a time).

## Also applied to other installs on this PC (2026-12-30)

### Ubuntu 26.04.1 LTS (`/dev/sda2`, resolute)
Already present: fuller `99-sonicde-performance.conf` VM tuning and root
`noatime`; `zram-config`.

Applied:
- `/etc/sysctl.d/99-hardfreeze-recovery.conf` (`kernel.sysrq = 244`)
- `/etc/systemd/system/user-.slice.d/50-limits.conf` (`MemoryMax=70%`, `MemorySwapMax=40%`)
- `/etc/systemd/system/cups.service.d/50-limits.conf` (`MemoryHigh=4G`, `MemoryMax=6G`, `MemorySwapMax=2G`, `Nice=10`, best-effort IO priority 6)
- `earlyoom` 1.9.0-1 installed/enabled with the same conservative `/etc/default/earlyoom` policy
- `ananicy-cpp` binary/service copied from the 24.04 build + CachyOS `/etc/ananicy.d` rules; `ananicy-cpp.service` enabled (binary verified in chroot)

### AlmaLinux 10.3 (`/dev/sda6`)
Already present: `earlyoom` installed/enabled (Fedora-style config, left as-is),
VM tuning (`swappiness=80`, `page-cluster=0`, dirty tuning), root `noatime`,
`zram-swap` enabled.

Applied:
- `/etc/sysctl.d/99-hardfreeze-recovery.conf` (`kernel.sysrq = 244`, overrides Alma default `16`)
- `/etc/systemd/system/user-.slice.d/50-limits.conf` (`MemoryMax=70%`, `MemorySwapMax=40%`)
- `/etc/systemd/system/cups.service.d/50-limits.conf` (`MemoryHigh=4G`, `MemoryMax=6G`, `MemorySwapMax=2G`, `Nice=10`, best-effort IO priority 6)
- `ananicy-cpp` binary/service copied + CachyOS `/etc/ananicy.d` rules; `ananicy-cpp.service` enabled

### Slackware 15.0 (`/dev/sdb4`, sysvinit, no systemd)
Applied (sysvinit-compatible equivalents):
- `/etc/sysctl.d/99-sonicde-performance.conf` (same VM tuning) and `/etc/sysctl.d/99-hardfreeze-recovery.conf` (`kernel.sysrq = 244`)
- root fstab `defaults,noatime` (backup `fstab.bak`)
- CUPS niced in `/etc/rc.d/rc.cups` (`nice -n 10 ionice -c2 -n6 /usr/sbin/cupsd`)

Not applicable on Slackware: systemd slice/cups drop-ins, systemd unit enablement;
`earlyoom`/`ananicy-cpp` not installed (would need manual build + rc scripts).

## Verification

```bash
sysctl kernel.sysrq vm.page-cluster vm.dirty_ratio vm.dirty_background_ratio
systemctl is-active earlyoom ananicy-cpp cups
systemctl show cups --property=MemoryHigh,MemoryMax,MemorySwapMax,Nice,IOSchedulingClass,IOSchedulingPriority
findmnt -no OPTIONS /
swapon --show
```

## Rollback

```bash
# sysctl
sudo cp /etc/sysctl.d/99-sonicde-performance.conf.bak /etc/sysctl.d/99-sonicde-performance.conf
sudo rm -f /etc/sysctl.d/99-hardfreeze-recovery.conf
sudo sysctl --system

# fstab (revert noatime)
sudo cp /etc/fstab.bak /etc/fstab
sudo mount -o remount,defaults /

# earlyoom
sudo systemctl disable --now earlyoom

# user slice / cups limits
sudo rm -rf /etc/systemd/system/user-.slice.d/50-limits.conf
sudo rm -rf /etc/systemd/system/cups.service.d/50-limits.conf
sudo systemctl daemon-reload && sudo systemctl restart cups

# ananicy-cpp
sudo systemctl disable --now ananicy-cpp
```
