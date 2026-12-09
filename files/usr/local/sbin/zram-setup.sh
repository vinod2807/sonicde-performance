#!/bin/bash
# ZRAM swap: compressed RAM swap in front of HDD swap. Idempotent.
set -u
if swapon --show=NAME --noheadings 2>/dev/null | grep -qx '/dev/zram0'; then
    exit 0
fi
if [ ! -e /dev/zram0 ]; then
    # Module reload creates the device; hot_add sysfs is read-only (0400)
    # on this kernel, so do not rely on it.
    modprobe -r zram 2>/dev/null || true
    modprobe zram num_devices=1 || exit 1
fi
# udev creates the /dev node asynchronously after modprobe; wait for it.
for _ in $(seq 1 50); do
    [ -e /dev/zram0 ] && break
    sleep 0.1
done
[ -e /dev/zram0 ] || exit 1
# NOTE: do NOT `zramctl --reset` here: on this kernel reset removes the
# device entirely. A fresh/reloaded device has disksize 0; configure directly.
# Configuring immediately after modprobe can return EBUSY; retry briefly.
configured=0
for _ in $(seq 1 20); do
    if zramctl /dev/zram0 --size 4GiB --algorithm lz4 2>/dev/null; then
        configured=1
        break
    fi
    sleep 0.5
done
[ "$configured" = 1 ] || exit 1
mkswap --label zram0 /dev/zram0 >/dev/null || exit 1
swapon --priority 100 /dev/zram0
