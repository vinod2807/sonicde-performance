# ZapFast keyring fix under autologin

ZapFast (native WhatsApp client) stores its encrypted message-archive key in
the OS keyring via the Secret Service (`org.freedesktop.secrets`; the binary
uses `keyring-core` with the zbus Secret Service store). On this Arch/SonicDE
install that failed under the autologin session. This page records the
diagnosis, the fix, and the rollback.

> The keyring password chosen below is **intentionally not recorded** in this
> repository. Substitute your own; never commit a real password.

## Symptom

ZapFast showed:

```text
Could not save the archive key in the OS keyring:
Couldn't access platform storage: SS error: result not returned from SS API
```

and `~/.local/state/zapfast/zapfast.log` contained:

```text
could not unlock the message archive: Unlock your OS keyring and restart
ZapFast: Platform failure: zbus error:
org.freedesktop.DBus.Error.ServiceUnknown: The name is not activatable
```

## Root cause

Two problems stacked:

1. **No activatable Secret Service provider.** The provider was KDE's
   `ksecretd` (`sonic-frameworks-keyring`), activated as
   `org.kde.secretservicecompat`. It owns `org.freedesktop.secrets` while
   running, but the package ships **no** `org.freedesktop.secrets.service`
   D-Bus activation file. Whenever `ksecretd` was not running, the name was
   simply not activatable, so ZapFast got `ServiceUnknown`.
2. **Autologin cannot unlock via PAM.** The session is
   `soniclogin-autologin` (`/etc/pam.d/soniclogin-autologin` ends the auth
   stack with `pam_permit.so`), so PAM has no user password to hand to
   `pam_kwallet5.so`. The same pattern was seen on the (read-only inspected)
   AlmaLinux install: `pam_kwallet5(soniclogin-autologin:session):
   open_session called without kwallet5_key`; a real password login unlocked
   KWallet via `pam_sm_authenticate`/`pam_sm_open_session` and the problem
   disappeared there. On the Kubuntu install, `gnome-keyring` +
   `pam_gnome_keyring.so auto_start` unlocked the login keyring during a
   password login (`gkr-pam: unlocked login keyring`) and ZapFast worked.

## Diagnosis (read-only)

```bash
busctl --user list | grep -i secret
# Before the fix: org.freedesktop.secrets owned by ksecretd only while
# running; nothing activatable for that name when it exits.

grep "could not unlock the message archive" ~/.local/state/zapfast/zapfast.log

cat /etc/pam.d/soniclogin-autologin
# auth ends with pam_permit.so; pam_gnome_keyring/pam_kwallet5 are optional.
```

Do not use `secret-tool lookup` for a read-only check while the keyring may
be locked: it can trigger an interactive unlock prompt.

## Fix applied

Use GNOME Keyring as the `org.freedesktop.secrets` provider (the Kubuntu
arrangement), with a login keyring unlocked for this session.

### 1. Install GNOME Keyring

```bash
sudo pacman -S --needed gnome-keyring
```

This provides `org.freedesktop.secrets.service` (D-Bus activation), the
`gnome-keyring-daemon.socket` user socket (enabled by the package), and
`/usr/lib/security/pam_gnome_keyring.so`. The autologin PAM stack already
contains `pam_gnome_keyring.so auto_start` (optional lines), so no PAM edit
was needed.

### 2. Disable the KDE Secret Service provider

```bash
pkill -x ksecretd || true

sudo mv /usr/share/dbus-1/services/org.kde.secretservicecompat.service \
        /usr/share/dbus-1/services/org.kde.secretservicecompat.service.disabled-gnome-keyring
```

Mask its session autostart (mirrored at
`files/home/.config/autostart/org.kde.ksecretd.desktop`):

```ini
# ~/.config/autostart/org.kde.ksecretd.desktop
[Desktop Entry]
Type=Application
Name=KDE Wallet Service
Hidden=true
```

Also make sure the KDE wallet defaults are set
(`files/home/.config/kwalletrc.snippet`):

```ini
[Wallet]
Default Wallet=Default keyring
First Use=false
```

KDE apps keep using `kwalletd6` directly; only the Secret Service provider
for `org.freedesktop.secrets` changes.

### 3. Create the login keyring with a chosen password

```bash
mkdir -p ~/.local/share/keyrings

printf '%s\n' '<keyring-password>' | gnome-keyring-daemon --unlock --components=secrets

printf 'login' > ~/.local/share/keyrings/default
chmod 600 ~/.local/share/keyrings/default \
          ~/.local/share/keyrings/login.keyring \
          ~/.local/share/keyrings/user.keystore
```

Notes:

- `--unlock` creates the keyring if missing and unlocks it, reading the
  password from stdin.
- `--login` (what PAM runs) only unlocks an existing keyring; it does not
  create one.
- A cold `gnome-keyring-daemon --start` against a locked keyring prompts via
  `gcr-prompter`. That is expected and was the "incorrect password" prompt
  seen during testing when a non-matching password was entered.

### 4. Start the daemon in the KDE session

The upstream autostart file is GNOME-only (`OnlyShowIn=GNOME;...`), so install
a user copy without that restriction (mirroring the applied change):

```bash
sed '/^OnlyShowIn=/d' /etc/xdg/autostart/gnome-keyring-secrets.desktop \
  > ~/.config/autostart/gnome-keyring-secrets.desktop
```

D-Bus activation and `pam_gnome_keyring.so auto_start` are the other two
start paths; this autostart copy is belt-and-braces for a KDE session.

### 5. Restart ZapFast

```bash
zapfast        # verify, then: zapfast quit
```

## Behaviour after the fix (autologin tradeoff)

With a **non-blank** keyring password, `pam_permit` autologin supplies no
password, so PAM cannot unlock the keyring at boot. The keyring stays locked
until the first Secret Service use in the session, which shows the GNOME
unlock prompt (`gcr-prompter`) once; enter the keyring password and it stays
unlocked for the session. Dismissing the prompt makes ZapFast report the
keyring error again — unlock first, then relaunch ZapFast.

A **blank-password** login keyring is the zero-prompt alternative
(`printf '\n' | gnome-keyring-daemon --unlock --components=secrets`): PAM
feeding the empty password unlocks it automatically under autologin. The
tradeoff is that any process running as the user can read the stored secrets
without a password. On this machine the blank variant was tested first, then
replaced with the user's chosen non-blank password at their request.

## Verification

```bash
busctl --user list | grep org.freedesktop.secrets
# Expected: owned by gnome-keyring-d (activatable even when not running).

busctl --user get-property org.freedesktop.secrets \
  /org/freedesktop/secrets/collection/login \
  org.freedesktop.Secret.Collection Locked
# Expected: b false (while unlocked).

printf 'testval\n' | secret-tool store --label='zapfast-test' application zapfast-test
secret-tool lookup application zapfast-test   # Expected: testval
secret-tool clear application zapfast-test

grep -c "could not unlock the message archive" ~/.local/state/zapfast/zapfast.log
# Expected after a successful start: 0; log shows "link: connecting".
```

After the fix, ZapFast started without the archive error and proceeded to
connect (it reported `link: unlinked`, i.e. the WhatsApp device still had to
be linked on this Arch install — separate from the keyring fix).

## Rollback

```bash
# Restore the KDE Secret Service provider
pkill -x gnome-keyring-d || true
sudo mv /usr/share/dbus-1/services/org.kde.secretservicecompat.service.disabled-gnome-keyring \
        /usr/share/dbus-1/services/org.kde.secretservicecompat.service

rm ~/.config/autostart/org.kde.ksecretd.desktop \
   ~/.config/autostart/gnome-keyring-secrets.desktop

sudo pacman -R gnome-keyring   # optional; removes the GNOME provider
# Log out/in so ksecretd autostarts again.
```

Secrets saved only in the GNOME `login` keyring do not migrate to KWallet
automatically; if ZapFast's archive key was saved there, restoring the KDE
provider means ZapFast will need a fresh archive key (and likely re-linking
the WhatsApp device).

## Files changed on this machine

```text
/usr/share/dbus-1/services/org.kde.secretservicecompat.service
  -> renamed to ...service.disabled-gnome-keyring (backup kept)
/usr/share/dbus-1/services/org.freedesktop.secrets.service
  -> provided by the gnome-keyring package
~/.config/autostart/org.kde.ksecretd.desktop          (Hidden=true mask)
~/.config/autostart/gnome-keyring-secrets.desktop     (generated via sed)
~/.config/kwalletrc                                  (Default Wallet, First Use=false)
~/.local/share/keyrings/{default,login.keyring,user.keystore}
```

## AlmaLinux note (2026-12-09): not applied, not needed there

On the AlmaLinux install ZapFast works with the stock KDE provider:
`org.freedesktop.secrets` is owned by `ksecretd`, gnome-keyring is not
installed, `~/.config/kwalletrc` has no `Default Wallet` override, and
`~/.local/state/zapfast/zapfast.log` contains zero “could not unlock the
message archive” errors. The PAM stacks there include optional
`pam_kwallet`/`pam_gnome_keyring` lines, but the session that runs ZapFast
successfully does not hit the Arch autologin failure mode. Treat the fix
above as specific to the Arch `soniclogin-autologin` + `pam_permit`
combination; do not port the provider switch to Alma without a reproduced
failure.
