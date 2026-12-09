# Baloo, Qt environment, and KDE modules

## Baloo file indexer

Baloo is disabled and masked. The exclude filters are kept so that re-enabling
the indexer later will not immediately index build trees or caches.

`~/.config/baloofilerc`:

```ini
[Basic Settings]
Indexing-Enabled=false

[Directories]
exclude folders[$e]=

[General]
dbVersion=2
exclude filters=.*/,node_modules/*,.git/*,__pycache__/*,CMakeFiles/*,core-dumps/*,lost+found/*
```

File: [`files/home/.config/baloofilerc`](../files/home/.config/baloofilerc).

Apply:

```bash
kwriteconfig6 --file baloofilerc --group "Basic Settings" --key Indexing-Enabled false

# Optional excludes (also present in the reference Kubuntu config)
kwriteconfig6 --file baloofilerc --group General --key "exclude filters" \
  '.*/,node_modules/*,.git/*,__pycache__/*,CMakeFiles/*,core-dumps/*,lost+found/*'

balooctl6 disable
systemctl --user mask --now kde-baloo.service
```

Verify:

```bash
systemctl --user is-enabled kde-baloo.service
systemctl --user is-active kde-baloo.service
balooctl6 status | head -3
pgrep -a baloo || echo "no baloo process"
```

Expected:

```text
masked
inactive
Baloo is currently disabled. To enable, please run balooctl enable
no baloo process
```

Tradeoff: KRunner/Dolphin file-content search no longer works. Dolphin still
browses files normally.

Restore:

```bash
systemctl --user unmask kde-baloo.service
balooctl6 enable
kwriteconfig6 --file baloofilerc --group "Basic Settings" --key Indexing-Enabled true
```

## Qt / KDE environment

`~/.config/environment.d/99-sonicde-performance.conf`:

```ini
# SonicDE responsiveness: avoid accessibility-bus chatter and debug logging
# in Qt/KDE applications. Remove this file to restore defaults.
QT_ACCESSIBILITY=0
QT_LINUX_ACCESSIBILITY_ALWAYS_ON=0
QT_LOGGING_RULES=*.debug=false
```

File: [`files/home/.config/environment.d/99-sonicde-performance.conf`](../files/home/.config/environment.d/99-sonicde-performance.conf).

Apply by creating the file and logging out/in (or reboot). The variables apply
to newly started applications; a reboot/logout gives the full effect.

Verify from a newly launched application:

```bash
tr '\0' '\n' < "/proc/$(pgrep -n -x sonic-win)/environ" \
  | grep -E 'QT_ACCESSIBILITY|QT_LOGGING_RULES'
```

Tradeoff: accessibility tooling that relies on the Qt accessibility bus will
not work. Remove the file if a screen reader is needed.

## KDE user units masked

These session units are not needed and were masked:

```bash
systemctl --user mask 'app-geoclue\x2ddemo\x2dagent@autostart.service'
systemctl --user mask obex.service
```

Why:

- `app-geoclue...` is the Geoclue demo agent, not a real location provider.
- `obex.service` is the Bluetooth OBEX file-transfer service; no Bluetooth
  hardware is present.

Verify:

```bash
systemctl --user is-enabled 'app-geoclue\x2ddemo\x2dagent@autostart.service'
systemctl --user is-enabled obex.service
```

Expected: `masked` for both.

Restore:

```bash
systemctl --user unmask 'app-geoclue\x2ddemo\x2dagent@autostart.service'
systemctl --user unmask obex.service
```

## Browser integration reminder

The `browserintegrationreminder` KDE module is disabled. This is a
notification/reminder module, not a functional requirement.

`~/.config/kded5rc`:

```ini
[Module-browserintegrationreminder]
autoload=false

[Module-device_automounter]
autoload=false
```

`~/.config/kded6rc`:

```ini
[Module-browserintegrationreminder]
autoload=false
```

Files: [`files/home/.config/kded5rc`](../files/home/.config/kded5rc),
[`files/home/.config/kded6rc`](../files/home/.config/kded6rc).

Apply at runtime for the current session:

```bash
qdbus6 org.kde.kded6 /kded \
  org.kde.kded6.setModuleAutoloading browserintegrationreminder false
qdbus6 org.kde.kded6 /kded \
  org.kde.kded6.unloadModule browserintegrationreminder
```

Verify:

```bash
qdbus6 org.kde.kded6 /kded \
  org.kde.kded6.isModuleAutoloaded browserintegrationreminder
```

Expected: `false`.

Note: `device_automounter` was already disabled in the reference setup. It is
kept in the snippet for completeness; it was not newly introduced on this
machine.

## AlmaLinux notes (2026-12-09)

- The exclude filters above were added to Alma's `baloofilerc` during the
  audit (they were missing; indexing was already off and `kde-baloo` masked).
- `plasma-baloorunner.service` is now also **masked** on Alma: indexing was
  off, but the runner daemon still ran (~53 MB RSS) serving the dead backend.
- `browserintegrationreminder` `autoload=false` was added to both `kded6rc`
  and `kded5rc` on Alma.
- `qdbus6` is **not installed** on Alma; verify KWin via busctl instead:
  `busctl --user get-property org.kde.KWin /Compositor org.kde.kwin.Compositing active`
  → `b false`, and `... compositingType` → `s "none"`. `scripts/verify.sh`
  handles both.
