# Verification and rollback

## One-shot read-only check

```bash
./scripts/verify.sh
```

The script only reads state. It does not change anything.

## Manual checklist

### Kernel and crash fixes

```bash
cat /proc/cmdline
cat /sys/module/intel_idle/parameters/max_cstate
cat /sys/module/snd_hda_intel/parameters/power_save
cat /sys/module/snd_hda_intel/parameters/power_save_controller
cat /sys/devices/system/cpu/cpu0/cpuidle/state*/name
```

Expected: all three parameters present, `1`, `0`, `N` (`power_save_controller`
is a boolean; `N` means `0`), and only `POLL`/`C1`.

### sysctl

```bash
sysctl vm.swappiness vm.vfs_cache_pressure
```

Expected: `10` and `50` on Arch; on AlmaLinux since 2026-12-09: `80`
and `50` (zram-fronted — also check `vm.page-cluster = 0`).

### KWin

```bash
qdbus6 org.kde.KWin /Compositor active
qdbus6 org.kde.KWin /Compositor compositingType
systemctl --user show sonic-win.service -p Environment
```

Expected: `false`, `none`, and `KWIN_COMPOSE=N`.

### Baloo and user units

```bash
systemctl --user is-enabled kde-baloo.service
systemctl --user is-active kde-baloo.service
systemctl --user is-enabled 'app-geoclue\x2ddemo\x2dagent@autostart.service'
systemctl --user is-enabled obex.service
```

Expected: `masked`, `inactive`, `masked`, `masked`.

### System services

```bash
systemctl is-enabled \
  systemd-networkd.service \
  systemd-networkd.socket \
  systemd-networkd-wait-online.service \
  NetworkManager-wait-online.service \
  systemd-homed.service \
  systemd-homed-activate.service \
  bluetooth.service \
  ModemManager.service
```

Expected: `disabled` for all except `ModemManager.service` (`masked`).

### Secret Service / ZapFast keyring

```bash
busctl --user list | grep org.freedesktop.secrets
busctl --user get-property org.freedesktop.secrets \
  /org/freedesktop/secrets/collection/login \
  org.freedesktop.Secret.Collection Locked
ls /usr/share/dbus-1/services/org.kde.secretservicecompat.service.disabled-gnome-keyring
grep -c "could not unlock the message archive" ~/.local/state/zapfast/zapfast.log
```

Expected: name owned by `gnome-keyring-d` (or activatable); `Locked` is
`b false` while unlocked (may be `b true` right after an autologin boot,
before the once-per-session unlock prompt); the `.disabled-gnome-keyring`
file exists; archive-error count is `0` after a successful ZapFast start.
See [08-zapfast-keyring-autologin.md](08-zapfast-keyring-autologin.md).

### LocalSend renderer

```bash
pacman -Q localsend
ls ~/.local/share/org.localsend.localsend_app/software_rendering
coredumpctl list | grep localsend_app
pgrep -a localsend
```

Expected: `localsend 1.19.0-1` (or newer); the `software_rendering` marker
exists; the only LocalSend core dump is the original pre-fallback crash
(none newer). See
[10-localsend-software-renderer.md](10-localsend-software-renderer.md).

### Networking, DNS, and failures

```bash
nmcli -t -f DEVICE,STATE,CONNECTION device
getent hosts archlinux.org
resolvectl query archlinux.org
systemctl --failed --no-pager
```

Expected: the wired device is `connected`; DNS resolves; zero failed units.

### AlmaLinux 10 additions (doc 11)

```bash
zramctl; swapon --show                       # 4G lz4, prio 100 ahead of HDD swap
cat /sys/block/sda/queue/scheduler           # [bfq] on HDD, mq-deadline on SSD
findmnt -no OPTIONS /                        # rw,noatime,...
systemctl is-enabled tmp.mount zram-swap.service earlyoom.service app-preload.timer cups.socket
systemctl is-enabled cups.service sssd.service accounts-daemon.service
#   -> cups.socket enabled; cups.service/sssd/accounts-daemon disabled (required)
systemctl --user is-enabled plasma-baloorunner.service   # masked
grep -A2 '\[Preview\]' ~/.config/kiorc     # 5 / 5 MiB limits
ls /usr/lib64/qt6/plugins/plasma/applets/ | grep -E 'weather|vault|dwell|camera'  # empty
```

## Backups

A user-config backup was created before the changes:

```text
~/.config/sonicde-performance-backup-YYYYmmdd-HHMMSS/
├── kwinrc
├── baloofilerc
├── kdeglobals
├── kded5rc
├── environment.d/
├── systemd-user/
├── sysctl-before.txt
└── user-units-before.txt
```

The most recent path was recorded in
`~/.config/.sonicde-performance-last-backup`.

## Rollback by area

### KWin compositing

```bash
rm ~/.config/systemd/user/sonic-win.service.d/10-fast.conf
kwriteconfig6 --file kwinrc --group Compositing --key Enabled true
kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
# ...set other effects back to true as desired...
systemctl --user daemon-reload
systemctl --user restart sonic-win.service
```

### Baloo

```bash
systemctl --user unmask kde-baloo.service
balooctl6 enable
kwriteconfig6 --file baloofilerc --group "Basic Settings" --key Indexing-Enabled true
```

### Qt environment

```bash
rm ~/.config/environment.d/99-sonicde-performance.conf
```

Log out/in or reboot.

### User unit masks

```bash
systemctl --user unmask 'app-geoclue\x2ddemo\x2dagent@autostart.service'
systemctl --user unmask obex.service
```

### systemd services

```bash
sudo systemctl enable --now \
  systemd-networkd.service \
  systemd-networkd.socket \
  systemd-networkd-wait-online.service \
  NetworkManager-wait-online.service \
  systemd-homed.service \
  systemd-homed-activate.service \
  bluetooth.service

sudo systemctl unmask ModemManager.service
```

### sysctl

```bash
sudo rm /etc/sysctl.d/99-sonicde-performance.conf
sudo sysctl --system
```

### KDE modules

```bash
rm ~/.config/kded6rc
kwriteconfig6 --file kded5rc --group Module-browserintegrationreminder --key autoload true
qdbus6 org.kde.kded6 /kded \
  org.kde.kded6.setModuleAutoloading browserintegrationreminder true
```

### Secret Service provider (ZapFast fix)

```bash
sudo mv /usr/share/dbus-1/services/org.kde.secretservicecompat.service.disabled-gnome-keyring \
        /usr/share/dbus-1/services/org.kde.secretservicecompat.service
rm ~/.config/autostart/org.kde.ksecretd.desktop \
   ~/.config/autostart/gnome-keyring-secrets.desktop
# Optional: sudo pacman -R gnome-keyring
```

Log out/in so `ksecretd` autostarts again. Secrets saved only in the GNOME
login keyring do not migrate to KWallet automatically. Full details:
[08-zapfast-keyring-autologin.md](08-zapfast-keyring-autologin.md).

### LocalSend renderer

```bash
rm ~/.local/share/org.localsend.localsend_app/software_rendering
# Also turn software rendering off in LocalSend's Settings if enabled there,
# and unset FLUTTER_LINUX_RENDERER if set in your environment.
```

This restores the default GL renderer (which aborts on launch on this
machine). Details: [10-localsend-software-renderer.md](10-localsend-software-renderer.md).

### AlmaLinux additions (doc 11)

```bash
# zram + sysctl: restore swappiness=10 (and drop page-cluster/dirty keys), then
sudo systemctl disable --now zram-swap.service
sudo sysctl -p /etc/sysctl.d/99-sonicde-performance.conf
# BFQ: sudo rm /etc/udev/rules.d/60-hdd-scheduler.rules
sudo sh -c 'echo mq-deadline > /sys/block/sda/queue/scheduler'
# noatime/tmpfs: restore fstab from backup, then
sudo systemctl disable tmp.mount; sudo systemctl daemon-reload
# journal cap: sudo rm /etc/systemd/journald.conf.d/10-performance.conf
sudo systemctl restart systemd-journald.service
# sssd / accounts-daemon: sudo systemctl enable --now sssd.service accounts-daemon.service
# (colord/fwupd are static D-Bus units; enable is not applicable — they activate on demand)
# Firefox: delete the profile user.js and restart Firefox
# Baloo runner: systemctl --user unmask plasma-baloorunner.service
# earlyoom: sudo systemctl disable --now earlyoom.service   # config: /etc/default/earlyoom
# Dolphin preview: remove the [Preview] keys from ~/.config/kiorc
# App warmer: sudo systemctl disable --now app-preload.timer
sudo rm /etc/systemd/system/app-preload.{service,timer} /usr/local/sbin/app-preload.sh
sudo systemctl daemon-reload
# Widget packages: follow RESTORE in files/opt/disabled-plasmoids.txt
```

## Full config restore

```bash
BK="$(cat ~/.config/.sonicde-performance-last-backup)"
cp -a "$BK/kwinrc" "$BK/baloofilerc" "$BK/kdeglobals" "$BK/kded5rc" ~/.config/
cp -a "$BK/environment.d/." ~/.config/environment.d/ 2>/dev/null || true
# Review systemd-user before copying it back; it can overwrite newer units.
```

Then re-enable services and reload:

```bash
systemctl --user daemon-reload
sudo systemctl daemon-reload
```
