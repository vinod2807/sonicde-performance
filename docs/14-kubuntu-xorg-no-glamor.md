# Kubuntu Xorg: disable glamor on Intel ILK (modesetting)

On the Kubuntu 24.04 install (`/dev/sda3`), Xorg hung during glamor
initialization with the `modesetting` driver on this machine's Intel
Ironlake (ILK) integrated graphics. Disabling glamor acceleration avoids the
hang at the cost of 3D acceleration.

Matching config file:
`files/etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf`.

## Scope

- **Applied on:** Kubuntu 24.04.5 LTS, partition `/dev/sda3` (mounted for the
  change, then unmounted).
- **Hardware:** Intel Core i5-650 (Clarkdale) integrated graphics, which this
  platform exposes as Intel Ironlake (ILK) / `i915`.
- **Session:** X11 with KDE Plasma (`modesetting` Xorg driver).
- **Not applied to:** the Arch, AlmaLinux, or Ubuntu 26.04 installs.
- **Related:** this is the same `/dev/sda3` install covered by the Ubuntu
  24.04 anti-freeze/performance hardening in
  [doc 13](13-ubuntu2404-anti-freeze.md).

## Symptom and root cause

Xorg hung during glamor initialization when using the `modesetting` driver.
Glamor provides acceleration on top of the modesetting driver; on ILK
hardware it does not initialize reliably here and blocks the X server from
coming up. The fix configures the device to use the `modesetting` driver
with `AccelMethod` set to `none`, which disables glamor.

## Fix applied

Created `/etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf` as
`root:root`, mode `644`:

```xorg.conf
Section "Device"
    Identifier "Intel ILK modesetting (no glamor)"
    Driver "modesetting"
    Option "AccelMethod" "none"
EndSection
```

Equivalent command (run inside the Kubuntu installation):

```bash
sudo install -o root -g root -m 644 /dev/stdin \
  /etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf <<'EOF'
Section "Device"
    Identifier "Intel ILK modesetting (no glamor)"
    Driver "modesetting"
    Option "AccelMethod" "none"
EndSection
EOF
```

The change takes effect on the next boot (or Xorg restart).

## Verification

After rebooting Kubuntu:

```bash
stat -c '%U:%G %a %n' /etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf
# root:root 644 /etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf
cat /etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf

# Confirm Xorg came up without glamor initialization:
journalctl -b _COMM=Xorg --no-pager | grep -iE 'glamor|modesetting|EE|\(!!\)'
# Session log for a user-started Xorg (when present):
grep -iE 'glamor|modesetting' ~/.local/share/xorg/Xorg.0.log 2>/dev/null || true
```

Expected result: the X session starts without hanging during glamor init.
`scripts/verify.sh` also prints the file and its ownership/mode when present.

## Tradeoffs

- **No 3D acceleration.** Disabling glamor leaves 2D/desktop rendering
  unaccelerated and forces OpenGL/3D applications onto software rendering
  (slower; some GL apps may fail or fall back). This install prioritizes a
  stable boot on ILK hardware over acceleration.
- **Kubuntu-only workaround.** The config file exists only on `/dev/sda3`;
  the other installations continue to use their existing Xorg configuration.

## Rollback

Delete the config file and reboot:

```bash
sudo rm /etc/X11/xorg.conf.d/20-modesetting-no-glamor.conf
sudo reboot
```

Removing it restores the default `modesetting` acceleration path. If the
glamor hang returns and prevents a normal GUI boot, remove the file from a
TTY or recovery shell using the same command.
