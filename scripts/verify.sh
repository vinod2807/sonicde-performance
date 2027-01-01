#!/usr/bin/env bash
# Read-only verification for the SonicDE tweaks documented in this repo.
# Works on Arch and AlmaLinux 10 (distro-specific probes fall back gracefully).
set -uo pipefail

section() { printf '\n== %s ==\n' "$*"; }

section "Kernel cmdline"
cat /proc/cmdline

section "Crash-fix parameters"
for p in \
  /sys/module/intel_idle/parameters/max_cstate \
  /sys/module/snd_hda_intel/parameters/power_save \
  /sys/module/snd_hda_intel/parameters/power_save_controller
do
  [ -r "$p" ] && printf '%-60s %s\n' "$p" "$(cat "$p")"
done
printf 'cpuidle states: '
cat /sys/devices/system/cpu/cpu0/cpuidle/state*/name 2>/dev/null | tr '\n' ' '
echo

section "sysctl"
# Arch (doc 02): swappiness=10. Alma (doc 11): 80 with zram + page-cluster/dirty keys.
sysctl vm.swappiness vm.vfs_cache_pressure vm.page-cluster \
  vm.dirty_background_ratio vm.dirty_ratio vm.dirty_expire_centisecs 2>&1

section "KWin compositing"
if command -v qdbus6 >/dev/null 2>&1 && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  printf 'active: '; qdbus6 org.kde.KWin /Compositor active 2>&1 || true
  printf 'type:   '; qdbus6 org.kde.KWin /Compositor compositingType 2>&1 || true
elif [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  # AlmaLinux: qdbus6 is not installed; use busctl.
  printf 'active: '; busctl --user get-property org.kde.KWin /Compositor org.kde.kwin.Compositing active 2>&1 || true
  printf 'type:   '; busctl --user get-property org.kde.KWin /Compositor org.kde.kwin.Compositing compositingType 2>&1 || true
fi

section "User units"
for u in kde-baloo.service plasma-baloorunner.service 'app-geoclue\x2ddemo\x2dagent@autostart.service' obex.service; do
  printf '%-52s enabled=%-9s active=%s\n' "$u" \
    "$(systemctl --user is-enabled "$u" 2>&1)" \
    "$(systemctl --user is-active "$u" 2>&1)"
done

section "System services"
for u in \
  systemd-networkd.service systemd-networkd.socket \
  systemd-networkd-wait-online.service \
  systemd-networkd-varlink.socket \
  systemd-networkd-resolve-hook.socket \
  systemd-networkd-varlink-metrics.socket \
  NetworkManager-wait-online.service \
  systemd-homed.service systemd-homed-activate.service \
  bluetooth.service ModemManager.service \
  sssd.service accounts-daemon.service colord.service fwupd.service
do
  printf '%-52s enabled=%-9s active=%s\n' "$u" \
    "$(systemctl is-enabled "$u" 2>&1)" \
    "$(systemctl is-active "$u" 2>&1)"
done

section "Essentials still running"
for u in NetworkManager.service systemd-resolved.service cups.service cups.socket ecbd.service avahi-daemon.service sshd.service soniclogin.service; do
  printf '%-32s enabled=%-9s active=%s\n' "$u" \
    "$(systemctl is-enabled "$u" 2>&1)" \
    "$(systemctl is-active "$u" 2>&1)"
done
printf '%-32s (Alma required state: socket enabled, service disabled)\n' "cups note"

section "Secret Service (ZapFast keyring)"
if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  busctl --user list 2>/dev/null | grep 'org.freedesktop.secrets' || true
  printf 'login collection Locked: '
  busctl --user get-property org.freedesktop.secrets \
    /org/freedesktop/secrets/collection/login \
    org.freedesktop.Secret.Collection Locked 2>&1 | head -1 || true
fi
printf 'ksecretd dbus activation disabled: '
[ -e /usr/share/dbus-1/services/org.kde.secretservicecompat.service.disabled-gnome-keyring ] && echo yes || echo no
printf 'ksecretd autostart masked:     '
[ -f "$HOME/.config/autostart/org.kde.ksecretd.desktop" ] && echo yes || echo no
printf 'gnome-keyring socket:          '
systemctl --user is-enabled gnome-keyring-daemon.socket 2>&1 || true

section "Failed units"
systemctl --failed --no-pager 2>&1

section "Network"
command -v nmcli >/dev/null 2>&1 && nmcli -t -f DEVICE,STATE,CONNECTION device 2>&1
getent hosts archlinux.org | head -1

section "Baloo config"
grep -E 'Indexing-Enabled|exclude filters' "$HOME/.config/baloofilerc" 2>&1 || true

section "Fonts"
if command -v fc-match >/dev/null 2>&1; then
  printf 'office fonts (per-user dir): '
  find "$HOME/.local/share/fonts/office-fonts" -type f 2>/dev/null | wc -l
  printf 'office fonts (system dir):   '
  find /usr/share/fonts/office-fonts -type f 2>/dev/null | wc -l
  printf 'Calibri:        %s\n' "$(fc-match Calibri 2>&1)"
  printf 'Times New Roman: %s\n' "$(fc-match 'Times New Roman' 2>&1)"
  for l in hi bn pa gu or ta te kn ml; do
    printf 'lang=%-3s       %s\n' "$l" "$(fc-match "sans-serif:lang=$l" 2>&1)"
  done
  printf 'sans-serif (plain): %s\n' "$(fc-match 'sans-serif' 2>&1)"
  printf 'digit U+0030: %s\n' "$(fc-match 'sans-serif:charset=30' 2>&1)"
  printf 'emoji U+1F600: %s\n' "$(fc-match 'sans-serif:lang=und-zsye:charset=1F600' 2>&1)"
  printf 'fontconfig user config: %s\n' "$([ -f "$HOME/.config/fontconfig/fonts.conf" ] && echo yes || echo no)"
fi

section "LocalSend renderer"
if command -v pacman >/dev/null 2>&1; then
  pacman -Q localsend 2>&1 || true
elif command -v rpm >/dev/null 2>&1; then
  rpm -q localsend_app 2>&1 || true
fi
command -v localsend 2>&1 || true
printf 'software_rendering marker: '
[ -f "$HOME/.local/share/org.localsend.localsend_app/software_rendering" ] && echo yes || echo no
if command -v coredumpctl >/dev/null 2>&1; then
  printf 'latest localsend coredump:\n'
  coredumpctl list 2>/dev/null | grep localsend_app | tail -1 || echo '(none)'
fi
printf 'localsend running: %s\n' "$(pgrep -x localsend >/dev/null 2>&1 && echo yes || echo no)"

section "AlmaLinux HDD tuning (doc 11)"
command -v zramctl >/dev/null 2>&1 && zramctl 2>&1
swapon --show 2>&1
for d in sda sdb; do
  [ -r "/sys/block/$d/queue/scheduler" ] && printf '%-4s scheduler: %s\n' "$d" "$(cat "/sys/block/$d/queue/scheduler")"
done
printf 'root mount options: %s\n' "$(findmnt -no OPTIONS / 2>/dev/null)"
printf 'tmp.mount:          enabled=%s active=%s\n' \
  "$(systemctl is-enabled tmp.mount 2>&1)" "$(systemctl is-active tmp.mount 2>&1)"
printf '.cache mount unit:  %s\n' "$(systemctl is-enabled 'home-vinod-.cache.mount' 2>&1 || true)"
printf 'journal cap drop-in: %s\n' "$([ -f /etc/systemd/journald.conf.d/10-performance.conf ] && echo present || echo absent)"
printf 'earlyoom:           enabled=%s active=%s\n' \
  "$(systemctl is-enabled earlyoom.service 2>&1)" "$(systemctl is-active earlyoom.service 2>&1)"
printf 'app-preload.timer:  enabled=%s active=%s\n' \
  "$(systemctl is-enabled app-preload.timer 2>&1)" "$(systemctl is-active app-preload.timer 2>&1)"
printf 'Dolphin preview limits:\n'
grep -A2 '\[Preview\]' "$HOME/.config/kiorc" 2>&1 || true
printf 'Firefox user.js:    %s\n' "$(ls "$HOME"/.mozilla/firefox/*/user.js 2>/dev/null | head -1 || echo none)"

section "Disabled widget packages (doc 11 caveat)"
# Caveat: dnf updates to the owning packages may restore these .so files;
# if so, re-disable per doc 11 §12 / files/opt/disabled-plasmoids.txt.
for p in weather vault dwellclicker cameraindicator; do
  f="/usr/lib64/qt6/plugins/plasma/applets/org.kde.plasma.$p.so"
  if [ -e "$f" ]; then
    printf '%-18s PRESENT (restored by an update? re-disable per doc 11)\n' "$p"
  else
    printf '%-18s absent (disabled)\n' "$p"
  fi
done
printf 'brightness plugin:  %s\n' "$([ -e /usr/lib64/qt6/plugins/plasma/applets/org.kde.plasma.brightness.so ] && echo present || echo MISSING)"
printf 'printmanager plugin: %s\n' "$([ -e /usr/lib64/qt6/plugins/plasma/applets/org.kde.plasma.printmanager.so ] && echo present || echo MISSING)"

section "VLC volume (doc 12, Ubuntu install)"
# Expected where applied: qt-max-volume=300 and gain=3.000000.
# Kasts is intentionally stock: no LD_PRELOAD gain shim must be present.
grep -E '^qt-max-volume=|^gain=' "$HOME/.config/vlc/vlcrc" 2>&1 || true
printf 'kasts gain shim present: %s (expected no)\n' \
  "$([ -e "$HOME/.local/lib/vlc_gain_shim.so" ] && echo yes || echo no)"
printf 'kasts wrapper present:   %s (expected no)\n' \
  "$([ -e "$HOME/.local/bin/kasts-vlc300" ] && echo yes || echo no)"

section "Kubuntu Xorg no-glamor (doc 14, /dev/sda3 install)"
xorg_no_glamor=/etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf
if [ -e "$xorg_no_glamor" ]; then
  stat -c '%U:%G %a %n' "$xorg_no_glamor" 2>&1 || true
  cat "$xorg_no_glamor"
else
  printf '%s: not present (expected only on Kubuntu /dev/sda3)\n' "$xorg_no_glamor"
fi
