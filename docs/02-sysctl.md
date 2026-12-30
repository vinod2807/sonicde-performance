# sysctl tuning

> **AlmaLinux update (2026-12-09):** the values below are the Arch
> install's. AlmaLinux now runs zram-fronted tuning instead
> (`vm.swappiness=80`, `vm.page-cluster=0`, dirty writeback 5/10/500/100)
> because compressed-RAM swap makes cheaper swap preferable to evicting
> file cache on an HDD root. See [11-almalinux-hdd-tuning.md](11-almalinux-hdd-tuning.md) §1–2.
> If zram is disabled there, revert `swappiness` to 10.
>
> **Ubuntu 24.04 update (2026-12-30):** the Ubuntu 24.04 (noble) install on this
> same PC was updated to the same zram/HDD-friendly VM tuning (while keeping
> `vm.swappiness=10` because this install uses a lower-swappiness policy with
> zram+disk swap). See [13-ubuntu2404-anti-freeze.md](13-ubuntu2404-anti-freeze.md)
> and `files/etc/sysctl.d/99-sonicde-performance.ubuntu2404.conf`.

## Applied values (Arch)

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

Expected (Arch):

```text
vm.swappiness = 10
vm.vfs_cache_pressure = 50
```

On AlmaLinux: `vm.swappiness = 80`, `vm.vfs_cache_pressure = 50`
(plus `vm.page-cluster = 0` and the dirty-writeback keys in doc 11).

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
