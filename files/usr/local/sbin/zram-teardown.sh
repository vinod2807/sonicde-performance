#!/bin/bash
# Best-effort ZRAM teardown (failures ignored at shutdown).
swapoff /dev/zram0 2>/dev/null || true
zramctl --reset /dev/zram0 2>/dev/null || true
exit 0
