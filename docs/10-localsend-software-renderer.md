# LocalSend crash fix: software renderer fallback

LocalSend (`localsend 1.19.0-1`, a Flutter/GTK app) aborted on launch on this
machine. Its own built-in render check then enabled the software renderer on
the next launch, after which it starts normally. This page records the crash,
why it happens here, and how to verify/roll back.

## Symptom

LocalSend crashed immediately on launch (desktop icon or terminal). The user
journal showed a core dump:

```text
app-localsend@<hash>.service: Main process exited, code=dumped, status=6/ABRT
app-localsend@<hash>.service: Failed with result 'core-dump'.
```

`coredumpctl info` for the crashing PID showed the abort on the Flutter
raster thread (`io.flutter.rast`) inside `libepoxy`, called from
`libflutter_linux_gtk.so` — i.e. Flutter failed while creating/setting up its
OpenGL context, before rendering the first frame.

## Root cause

The default GL renderer does not come up on this machine/session:

- CPU/GPU: Intel Core i5-650 (Clarkdale) integrated graphics (`i915`); see
  the README machine table.
- Session: X11 with KWin compositing **off** (`active=false, type=none`;
  see [03-kwin-compositing.md](03-kwin-compositing.md)).

Other GL apps on this session show the same family of trouble (ZapFast's
eframe/glow integration logs `GLXBadFBConfig` context failures and falls
back). Flutter/epoxy instead aborts. Enabling KWin compositing might make
the GL path work, but that contradicts the performance tradeoff documented
in [03-kwin-compositing.md](03-kwin-compositing.md), so the software renderer
is used instead.

This is not a launcher problem: `/usr/bin/localsend` and the desktop entry
(`localsend.desktop`, `Exec=localsend`) run the same binary
(`/usr/lib/localsend/localsend_app`).

## Diagnosis

```bash
coredumpctl list
coredumpctl info <pid-of-localsend-coredump>

journalctl --user -b --no-pager | grep -i localsend

# Reproduce in a terminal to see stderr directly:
timeout 12 localsend
```

Harmless warnings that also appear and are **not** the crash cause:

```text
Failed to read XDG desktop portal settings: ... Requested setting not found
libayatana-appindicator is deprecated. Please use libayatana-appindicator-glib ...
```

## Fix: let the built-in fallback enable software rendering

LocalSend's runner performs a render check: if the previous launch exited
before rendering its first frame, the next launch enables the software
renderer and persists that choice with a marker file,
`~/.local/share/org.localsend.localsend_app/software_rendering`. In practice
the fix was simply launching LocalSend a second time:

```bash
localsend
```

The successful launch logs:

```text
** WARNING **: Using the software renderer. Not all features are supported.
This is not recommended.
To switch back to the default renderer, unset the FLUTTER_LINUX_RENDERER
environment variable.
...
[INFO] [Server] Server started. (Port: 53317, HTTPS only)
```

To force software rendering manually (e.g. for a terminal test):

```bash
FLUTTER_LINUX_RENDERER=software localsend
```

The persisted marker is the normal path; no environment variable, desktop-file
edit, or package change was needed.

## Verification

```bash
# App stays up (process comm is "localsend", not "localsend_app"):
pgrep -a localsend

# No new core dumps after the original crash:
coredumpctl list

# Desktop launch path works too:
gtk-launch localsend
```

Expected: the process remains running, the log reaches
`[Server] Server started`, and `coredumpctl list` shows no LocalSend entries
newer than the original crash.

## Tradeoffs

- The software renderer uses more CPU than GPU rendering and, per the app's
  own warning, may not support all features. For a file-transfer utility
  window this is an acceptable tradeoff on this hardware.
- If the app data directory is wiped or settings are reset, expect the
  **first** launch to crash once again and the second launch to re-enable
  software rendering automatically. That is the fallback working as designed,
  not a regression.

## Rollback

Return to the default (GL) renderer:

```bash
rm ~/.local/share/org.localsend.localsend_app/software_rendering
# Also turn software rendering off in LocalSend's own Settings if enabled
# there; unset FLUTTER_LINUX_RENDERER if set in your environment.
```

On this machine that brings back the launch abort described above.

## AlmaLinux note (2026-12-09)

LocalSend is also present and fixed on the AlmaLinux install: installed as
the `localsend_app` 1.19.0 rpm (Fedora package), and
`~/.local/share/org.localsend.localsend_app/software_rendering` exists.
No LocalSend coredump was present in the Alma check. Same fallback, same
tradeoff; `scripts/verify.sh` detects it without `pacman`.
