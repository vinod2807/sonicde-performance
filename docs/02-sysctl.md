# sysctl tuning

## Applied values

`/etc/sysctl.d/99-sonicde-performance.conf`:

```ini
# SonicDE desktop responsiveness tweaks (mirrored from the AlmaLinux install)
vm.vfs_cache_pressure = 50
vm.swappiness = 10
```

## Apply

```bash
sudo tee /etc/sysctl.d/99-sonicde-performance.conf >/dev/null <<'EOF'
# SonicDE desktop responsiveness tweaks (mirrored from the AlmaLinux install)
vm.vfs_cache_pressure = 50
vm.swappiness = 10
EOF

sudo sysctl --system
```

The file is also available at
[`files/etc/sysctl.d/99-sonicde-performance.conf`](../files/etc/sysctl.d/99-sonicde-performance.conf).

## Verify

```bash
sysctl vm.swappiness vm.vfs_cache_pressure
```

Expected:

```text
vm.swappiness = 10
vm.vfs_cache_pressure = 50
```

## Rationale

- `vm.swappiness = 10` makes the kernel prefer reclaiming page cache over
  swapping anonymous memory. On a desktop with 7.7 GiB RAM, this reduces
  premature swap-ins and keeps interactive applications responsive.
- `vm.vfs_cache_pressure = 50` tells the kernel to reclaim dentry/inode caches
  less aggressively, which helps repeated file-manager and desktop lookups.

## Caveats

- If the machine starts hitting memory pressure, raising `swappiness` (for
  example to `30` or `60`) can be healthier than forcing the kernel to avoid
  swap.
- These values came from the reference AlmaLinux install. They are not
  universal defaults.
- `vm.vfs_cache_pressure` below `100` can increase memory held in caches. It is
  a deliberate tradeoff on a desktop with enough RAM.

## Rollback

```bash
sudo rm /etc/sysctl.d/99-sonicde-performance.conf
sudo sysctl --system
```

If the values were also set elsewhere, reboot or set them explicitly:

```bash
sudo sysctl -w vm.swappiness=60
sudo sysctl -w vm.vfs_cache_pressure=100
```
