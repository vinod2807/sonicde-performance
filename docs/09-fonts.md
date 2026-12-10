# Fonts: Microsoft Office, Indic scripts, and emoji

Three font additions: the proprietary Microsoft Office/Windows families
(installed per-user from a private backup, **not** redistributed in this
public repo), the Noto Indic families, and the Noto color emoji font.

## 1. Microsoft Office fonts (per-user, proprietary)

- **Source:** a private personal-backup repository containing the font
  binaries plus an `install-fonts` script. The binaries are proprietary
  (Microsoft / ITC / Monotype) and must never be committed to a public repo.
- **Result:** 247 files installed to
  `~/.local/share/fonts/office-fonts` (about 78 MiB), no root required.

Apply (from a clone of that private repo):

```bash
./install-fonts
```

The installer copies `*.ttf`/`*.ttc` to
`${XDG_DATA_HOME:-~/.local/share}/fonts/office-fonts`, rebuilds the
fontconfig cache (`fc-cache -f`), and prints a verification table. All 17
spotlight families resolved: Arial, Arial Narrow, Calibri, Cambria,
Comic Sans MS, Consolas, Georgia, Impact, Meiryo, Tahoma, Times New Roman,
Trebuchet MS, Verdana, Webdings, Wingdings, Wingdings 2, Wingdings 3.

Re-running is safe (overwrites in place). `./install-fonts --check` reports
the installed state without changing anything.

Verify by hand:

```bash
fc-match Calibri            # -> ~/.local/share/fonts/office-fonts/CALIBRI.TTF
fc-match Cambria            # -> ~/.local/share/fonts/office-fonts/CAMBRIA.TTC
fc-match "Times New Roman"
fc-match Wingdings
```

Uninstall:

```bash
rm -rf "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/office-fonts"
fc-cache -f
```

Running applications (LibreOffice, ONLYOFFICE, browsers) must be restarted
to see the new families.

## 2. Indic scripts and emoji (Noto)

```bash
sudo pacman -S --needed noto-fonts noto-fonts-extra noto-fonts-emoji
```

| Package | Contents | Download / installed |
| --- | --- | --- |
| `noto-fonts` | Core Noto families incl. Devanagari, Bengali, Tamil, Telugu, Kannada, Malayalam, Gujarati, Gurmukhi, Oriya | 27.8 MiB / 106.8 MiB |
| `noto-fonts-extra` | Additional variants (UI, condensed, weights) for the same scripts, plus Sinhala | 67.3 MiB / 331.3 MiB |
| `noto-fonts-emoji` | Noto Color Emoji (was already installed; `--needed` makes this a no-op) | 9.2 MiB / 10.2 MiB |

Languages covered: Hindi/Marathi/Nepali/Sanskrit (Devanagari), Bengali and
Assamese, Punjabi (Gurmukhi), Gujarati, Odia (Oriya), Tamil, Telugu,
Kannada, Malayalam, and Sinhala.

Before this change, Telugu and Kannada had no installed coverage at all,
and the other Indic scripts fell back to generic fonts.

## 3. Fontconfig fallback rules (per-user)

Installing the packages is not enough: fontconfig's default fallback picked
FreeSans/Arial Unicode for several Indic scripts, and monochrome DejaVu Sans
for emoji. `~/.config/fontconfig/fonts.conf` fixes the selection order:

- Per language (`hi`, `mr`, `ne`, `sa`, `bn`, `as`, `pa`, `gu`, `or`, `ta`,
  `te`, `kn`, `ml`, `si`): prepend the matching `Noto Sans <script>` family.
- For generic `sans-serif`/`serif`: **append** (weak binding)
  `Noto Color Emoji` — never prepend. The emoji font claims coverage
  for space, `#`, `*` and digits `0-9` with full-em advances, so
  prepending it makes generic-sans sites (e.g. google.com) render
  widely spaced (bug seen 2026-12-09/10). Emoji runs
  (`lang=und-zsye`) still resolve to the color emoji font.

The file is in
[`files/home/.config/fontconfig/fonts.conf`](../files/home/.config/fontconfig/fonts.conf).

Rollback: delete `~/.config/fontconfig/fonts.conf` and run `fc-cache -f`.

## Verify

```bash
pacman -Q noto-fonts noto-fonts-extra noto-fonts-emoji

for l in hi bn pa gu or ta te kn ml si; do
  printf '%-4s -> %s\n' "$l" "$(fc-match "sans-serif:lang=$l")"
done

fc-match 'sans-serif'                                  # -> normal sans (Noto Sans), NOT emoji
fc-match 'sans-serif:charset=30'                       # digit 0 -> normal sans, NOT emoji
fc-match 'sans-serif:charset=41'                       # U+0041  -> normal sans (Noto Sans)
fc-match 'sans-serif:lang=und-zsye:charset=1F600'      # emoji run -> Noto Color Emoji

fc-match Calibri
find ~/.local/share/fonts/office-fonts -type f | wc -l   # 247
```

Expected: every Indic language resolves to its `Noto Sans <script>` family,
plain `sans-serif`/digits resolve to the normal sans font (not the emoji
font), emoji runs resolve to `Noto Color Emoji`, and office families resolve
into `~/.local/share/fonts/office-fonts/`.

`scripts/verify.sh` includes a Fonts section with the same checks.

## Not installed

- `noto-fonts-cjk`: CJK coverage was not requested. Install it the same way
  if Chinese/Japanese/Korean text needs proper shaping.
- `noto-fonts-emoji-3d`: an alternative emoji build; the standard
  `noto-fonts-emoji` already installed is used instead.

## AlmaLinux note (2026-12-09)

Applied on Alma during the audit: the `fonts.conf` above was installed to
`~/.config/fontconfig/fonts.conf` (emoji previously fell back to DejaVu
Sans; now resolves to Noto Color Emoji) and
`google-noto-sans-malayalam-fonts` was installed via dnf (Malayalam now
resolves to Noto Sans Malayalam). Alma package equivalents:
`google-noto-fonts-common`, `google-noto-color-emoji-fonts`,
`google-noto-sans-*-fonts`. The Office fonts live **system-wide** at
`/usr/share/fonts/office-fonts/` on Alma (not the per-user path above);
`fc-match Calibri` / `Times New Roman` resolve from there. `scripts/verify.sh`
counts both locations.
