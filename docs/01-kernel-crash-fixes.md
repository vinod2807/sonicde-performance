# Kernel crash fixes

These three kernel parameters were already present on the machine when the
performance work was done. They are documented here because they are the most
important stability fix on this hardware.

## Parameters

| Parameter | Value | Why |
| --- | --- | --- |
| `intel_idle.max_cstate` | `1` | Keeps the CPU out of deep C-states. On this Clarkdale-era platform, deep C-state entry/exit was associated with freezes. |
| `snd_hda_intel.power_save` | `0` | Disables HDA runtime power saving, which was associated with audio/controller hangs. |
| `snd_hda_intel.power_save_controller` | `0` | Keeps the HDA controller powered; avoids controller power-state transitions. |

Tradeoff: the CPU stays in the shallower C1 state, so idle power use and
temperature are slightly higher. Stability was the priority.

## Where it is configured

`/etc/default/grub`:

```bash
GRUB_CMDLINE_LINUX_DEFAULT="intel_idle.max_cstate=1 snd_hda_intel.power_save=0 snd_hda_intel.power_save_controller=0"
GRUB_CMDLINE_LINUX=""
```

The matching snippet is in
[`files/etc/default/grub.snippet`](../files/etc/default/grub.snippet).

## Apply / regenerate GRUB

Edit `/etc/default/grub` and append the three parameters to
`GRUB_CMDLINE_LINUX_DEFAULT`, then regenerate:

```bash
sudo grub-mkconfig -o /boot/grub/grub.cfg
```

On this machine the three parameters were verified in every Linux GRUB entry:

- Arch Linux (default and advanced)
- Ubuntu (latest and previous)
- openSUSE (normal and failsafe)
- AlmaLinux (current and previous)

Custom entries live in `/boot/grub/custom.cfg`; keep the parameters there as
well. If another bootloader is used (systemd-boot/BLS), add the same
parameters to the kernel command line there instead.

## Verify

```bash
cat /proc/cmdline

cat /sys/module/intel_idle/parameters/max_cstate
cat /sys/module/snd_hda_intel/parameters/power_save
cat /sys/module/snd_hda_intel/parameters/power_save_controller

cat /sys/devices/system/cpu/cpu0/cpuidle/state*/name
```

Expected:

```text
intel_idle.max_cstate=1 snd_hda_intel.power_save=0 snd_hda_intel.power_save_controller=0
1
0
N
POLL
C1
```

`power_save_controller` is a boolean parameter. Its sysfs file prints `N`/`Y`,
while the kernel command line uses `0`/`1`.

## Crash snapshot timer

A lightweight user timer records kernel state once per minute so a freeze can
be diagnosed after reboot.

| Item | Path |
| --- | --- |
| Script | `~/.local/bin/crash-debug-snapshot` |
| Service | `~/.config/systemd/user/crash-debug-snapshot.service` |
| Timer | `~/.config/systemd/user/crash-debug-snapshot.timer` |
| Logs | `~/.var/log/crash-debug-*` |

The script preserves the previous boot's snapshot, records `/proc/cmdline`,
the three parameter values, the available cpuidle states, and a filtered
kernel log.

Check it:

```bash
systemctl --user list-timers crash-debug-snapshot.timer
systemctl --user status crash-debug-snapshot.timer
tail -n 20 ~/.var/log/crash-debug-errors.log
```

Files are provided under [`files/home/.local/bin/`](../files/home/.local/bin/)
and [`files/home/.config/systemd/user/`](../files/home/.config/systemd/user/).

This timer is a diagnostic aid, not a performance optimization. Its cost is
small (`Nice=10`, idle I/O scheduling, one kernel-log read per minute).

## AlmaLinux note (2026-12-09)

On AlmaLinux 10 the same three parameters live in the BLS entries
(`/boot/loader/entries/*.conf`, `options` line) rather than a GRUB snippet.
All entries (current, previous, rescue) were verified to contain them, with
the same sysfs values (`1` / `0` / `N`, idle states `POLL C1`). The
crash-snapshot timer from this repo was also installed and verified on Alma
(see doc 11 §13).
