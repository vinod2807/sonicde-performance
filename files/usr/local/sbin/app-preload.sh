#!/bin/bash
# Idle app-library warmer: the `preload` package is unavailable on
# AlmaLinux 10 / EPEL 10, so this performs the same basic job manually:
# read shared libraries of common desktop apps into the page cache
# (run with nice=19 / idle I/O by the systemd unit) so cold launches
# from HDD are faster. No-op when the system is busy or low on RAM.
set -u

load1=$(awk '{print $1}' /proc/loadavg)
awk -v l="$load1" 'BEGIN{exit !(l < 2.0)}' || exit 0

avail=$(free -m | awk '/^Mem:/{print $7}')
[ "${avail:-0}" -gt 2048 ] || exit 0

apps=(
    /home/vinod/opt/firefox/firefox-bin
    /usr/bin/dolphin
    /usr/bin/konsole
)

for bin in "${apps[@]}"; do
    [ -x "$bin" ] || continue
    cat "$bin" >/dev/null 2>&1 || true
    ldd "$bin" 2>/dev/null \
        | awk '{for (i=1;i<=NF;i++) if ($i ~ /^\//) print $i}' \
        | sort -u \
        | while read -r lib; do
              [ -f "$lib" ] && cat "$lib" >/dev/null 2>&1
          done
done
