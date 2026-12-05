# KWin compositing and effects

## What changed

- KWin compositing is disabled.
- 25 individual visual effects are disabled.
- The `sonic-win` user service gets `KWIN_COMPOSE=N`.

This matches the reference AlmaLinux setup. Kubuntu also disables compositing,
but does not keep an explicit per-effect list (with compositing off, effects do
not load).

## Config

`~/.config/kwinrc` (relevant parts):

```ini
[Compositing]
Enabled=false

[Plugins]
blendchangesEnabled=false
blurEnabled=false
contrastEnabled=false
diminactiveEnabled=false
fadeEnabled=false
fadingpopupsEnabled=false
fallapartEnabled=false
fullscreenEnabled=false
glideEnabled=false
loginEnabled=false
logoutEnabled=false
magiclampEnabled=false
maximizeEnabled=false
mousemarkEnabled=false
scaleEnabled=false
sessionquitEnabled=false
sheetEnabled=false
slideEnabled=false
slidingpopupsEnabled=false
squashEnabled=false
startupfeedbackEnabled=false
thumbnailasideEnabled=false
trackmouseEnabled=false
windowapertureEnabled=false
wobblywindowsEnabled=false
```

The full snippet is at
[`files/home/.config/kwinrc.snippet`](../files/home/.config/kwinrc.snippet).

`~/.config/systemd/user/sonic-win.service.d/10-fast.conf`:

```ini
[Service]
Environment=KWIN_COMPOSE=N
```

File: [`files/home/.config/systemd/user/sonic-win.service.d/10-fast.conf`](../files/home/.config/systemd/user/sonic-win.service.d/10-fast.conf).

## Apply

```bash
kwriteconfig6 --file kwinrc --group Compositing --key Enabled false

for p in \
  blendchanges blur contrast diminactive fade fadingpopups fallapart \
  fullscreen glide login logout magiclamp maximize mousemark scale \
  sessionquit sheet slide slidingpopups squash startupfeedback \
  thumbnailaside trackmouse windowaperture wobblywindows
do
  kwriteconfig6 --file kwinrc --group Plugins --key "${p}Enabled" false
done

mkdir -p ~/.config/systemd/user/sonic-win.service.d
cat > ~/.config/systemd/user/sonic-win.service.d/10-fast.conf <<'EOF'
[Service]
Environment=KWIN_COMPOSE=N
EOF

systemctl --user daemon-reload
systemctl --user restart sonic-win.service
```

Restarting `sonic-win.service` restarts the window manager. Application windows
stay open; KWin reattaches to the existing X session.

## Verify

```bash
qdbus6 org.kde.KWin /Compositor active
qdbus6 org.kde.KWin /Compositor compositingType
systemctl --user show sonic-win.service -p Environment
```

Expected:

```text
false
none
Environment=KWIN_COMPOSE=N
```

Also check the drop-in is loaded:

```bash
systemctl --user show sonic-win.service -p DropInPaths
```

## Tradeoffs

- No KWin effects or compositor animations.
- The Overview/window-view hot corners (`BorderActivate=9/3`) will not work
  while compositing is off.
- On this X11 + old Intel i915 setup, the desktop is lighter without
  compositing. Modern GPUs may handle compositing easily, so this is not a
  universal recommendation.

## Restore compositing

```bash
rm ~/.config/systemd/user/sonic-win.service.d/10-fast.conf
kwriteconfig6 --file kwinrc --group Compositing --key Enabled true
systemctl --user daemon-reload
systemctl --user restart sonic-win.service
```

If you want KWin's default effects back, remove the `[Plugins]` entries or set
them to `true`.
