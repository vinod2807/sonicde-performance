# System services

## Disabled or masked

| Unit | Final state | Why | Restore |
| --- | --- | --- | --- |
| `systemd-networkd.service` | disabled, inactive | `NetworkManager` manages the wired connection | `sudo systemctl enable --now systemd-networkd.service` |
| `systemd-networkd.socket` | disabled, inactive | Same | `sudo systemctl enable --now systemd-networkd.socket` |
| `systemd-networkd-wait-online.service` | disabled, inactive | Not needed by the desktop; avoids boot delay | `sudo systemctl enable systemd-networkd-wait-online.service` |
| `systemd-networkd-varlink.socket` | disabled, inactive | networkd support socket | `sudo systemctl enable --now systemd-networkd-varlink.socket` |
| `systemd-networkd-resolve-hook.socket` | disabled, inactive | networkd/resolved hook | `sudo systemctl enable --now systemd-networkd-resolve-hook.socket` |
| `systemd-networkd-varlink-metrics.socket` | disabled, inactive | networkd metrics socket | `sudo systemctl enable --now systemd-networkd-varlink-metrics.socket` |
| `NetworkManager-wait-online.service` | disabled, inactive | Avoids boot wait for full connectivity | `sudo systemctl enable NetworkManager-wait-online.service` |
| `systemd-homed.service` | disabled, inactive | No homed-managed users | `sudo systemctl enable --now systemd-homed.service` |
| `systemd-homed-activate.service` | disabled, inactive | Companion to homed | `sudo systemctl enable systemd-homed-activate.service` |
| `bluetooth.service` | disabled, inactive | No Bluetooth adapter present | `sudo systemctl enable --now bluetooth.service` |
| `ModemManager.service` | masked, inactive | No WWAN/modem hardware; prevents D-Bus activation | `sudo systemctl unmask ModemManager.service` |

`systemd-networkd-persistent-storage.service` is a **static** unit. It was left
alone; it is not enabled and was not running.

## Apply

```bash
for u in \
  systemd-networkd.service \
  systemd-networkd.socket \
  systemd-networkd-wait-online.service \
  systemd-networkd-varlink.socket \
  systemd-networkd-resolve-hook.socket \
  systemd-networkd-varlink-metrics.socket \
  NetworkManager-wait-online.service \
  systemd-homed.service \
  systemd-homed-activate.service \
  bluetooth.service
do
  sudo systemctl disable --now "$u"
done

sudo systemctl mask ModemManager.service
```

Order matters less than the end state, but disable/stop networkd only after
confirming `NetworkManager` owns the connection.

## Verify

```bash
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
```

Expected: everything `disabled`/`inactive` except `ModemManager.service`, which
is `masked`/`inactive`.

## Kept enabled

These are required or actively used:

| Unit | Reason |
| --- | --- |
| `NetworkManager.service` | Wired networking |
| `systemd-resolved.service` | DNS resolution |
| `cups.service` / `cups.socket` | Configured printers |
| `ecbd.service` | Epson printer utility daemon |
| `avahi-daemon.service` / `.socket` | Printer/scanner discovery |
| `sshd.service` | Remote access |
| `soniclogin.service` | SonicDE login/session service |

`NetworkManager` and `systemd-resolved` were tested after networkd was
disabled: `nmcli` showed the wired connection, and both `getent hosts` and
`resolvectl query` resolved external names.

## Caveats

- Disabling `NetworkManager-wait-online.service` and
  `systemd-networkd-wait-online.service` means `network-online.target` can be
  reached before the network is actually usable. The only reverse dependency
  observed here was `archlinux-keyring-wkd-sync.service`; if you add services
  that require connectivity at boot, make them retry.
- Masking `ModemManager.service` is safe only when no WWAN modem is present.
  Check with `mmcli -L` and `lsusb`/`lspci` before copying this.
- Disabling `bluetooth.service` is safe only when no Bluetooth adapter exists.
  Check with `rfkill list` and `lsusb`.
- `systemd-homed` should stay enabled if any user is managed by homed. This
  machine uses ordinary `/etc/passwd` users.

## NetworkManager DNS note

`/etc/resolv.conf` is managed by NetworkManager and points at the local router.
`systemd-resolved` runs with `resolv.conf mode: foreign`, which is expected in
this setup. No changes were made to `nsswitch.conf`.
