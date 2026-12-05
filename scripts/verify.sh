#!/usr/bin/env bash
# Read-only verification for the SonicDE tweaks documented in this repo.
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
sysctl vm.swappiness vm.vfs_cache_pressure 2>&1

section "KWin compositing"
if command -v qdbus6 >/dev/null 2>&1 && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  printf 'active: '; qdbus6 org.kde.KWin /Compositor active 2>&1 || true
  printf 'type:   '; qdbus6 org.kde.KWin /Compositor compositingType 2>&1 || true
fi

section "User units"
for u in kde-baloo.service 'app-geoclue\x2ddemo\x2dagent@autostart.service' obex.service; do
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
  bluetooth.service ModemManager.service
do
  printf '%-52s enabled=%-9s active=%s\n' "$u" \
    "$(systemctl is-enabled "$u" 2>&1)" \
    "$(systemctl is-active "$u" 2>&1)"
done

section "Essentials still running"
for u in NetworkManager.service systemd-resolved.service cups.service ecbd.service avahi-daemon.service sshd.service soniclogin.service; do
  printf '%-32s enabled=%-9s active=%s\n' "$u" \
    "$(systemctl is-enabled "$u" 2>&1)" \
    "$(systemctl is-active "$u" 2>&1)"
done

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
  printf 'office fonts installed: '
  find "$HOME/.local/share/fonts/office-fonts" -type f 2>/dev/null | wc -l
  printf 'Calibri:        %s\n' "$(fc-match Calibri 2>&1)"
  printf 'Times New Roman: %s\n' "$(fc-match 'Times New Roman' 2>&1)"
  for l in hi bn pa gu or ta te kn ml; do
    printf 'lang=%-3s       %s\n' "$l" "$(fc-match "sans-serif:lang=$l" 2>&1)"
  done
  printf 'emoji U+1F600: %s\n' "$(fc-match 'sans-serif:charset=1F600' 2>&1)"
  printf 'fontconfig user config: %s\n' "$([ -f "$HOME/.config/fontconfig/fonts.conf" ] && echo yes || echo no)"
fi

section "LocalSend renderer"
pacman -Q localsend 2>&1 || true
printf 'software_rendering marker: '
[ -f "$HOME/.local/share/org.localsend.localsend_app/software_rendering" ] && echo yes || echo no
if command -v coredumpctl >/dev/null 2>&1; then
  printf 'latest localsend coredump:\n'
  coredumpctl list 2>/dev/null | grep localsend_app | tail -1 || echo '(none)'
fi
printf 'localsend running: %s\n' "$(pgrep -x localsend >/dev/null 2>&1 && echo yes || echo no)"
