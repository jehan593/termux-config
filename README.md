# Termux Config

> **FYI:** This project is fully vibe coded for my personal use and taste. It's shared publicly in case it's useful to you. Feel free to fork it and adapt it to your needs.

Personal configuration and setup scripts for [Termux](https://termux.dev/), the Android terminal app. Installs packages, links configuration files, applies the Nord theme, and adds command-line tools.

## What it sets up

- **Configuration** — Bash, Neovim, Starship, Topgrade, and Termux settings, linked from `home/` into your home folder
- **Nord theme** — terminal colors and matching wallpaper
- **Martian Mono** — Mono Regular for Termux and Yearwall, plus four font files in Android's shared `Fonts/MartianMono` folder
- **Services** — SSH and service startup scripts
- **Custom tools** (installed to `$PREFIX/bin`):
  - `wpm` — manage wireproxy SOCKS5 tunnels
  - `yearwall` — show year progress on your lock screen, updated daily
  - `shell` — access the Android shell through Shizuku. Run `shell setup` to configure it, `shell` to open it, or `shell scripts` to choose a bundled script

## Requirements

Termux on Android. `setup.sh` installs its own package dependencies; some tools need companion apps.

## Setup

```bash
git clone https://github.com/jehan593/termux-config.git ~/termux-config
cd ~/termux-config
bash setup.sh
```

Open Termux:Boot once after installing the app. After the first unlock on each
boot, its task runs the termux-services supervisor in the foreground so Android
can see that Termux is still active. This keeps a Termux notification visible
without requesting a wake lock. Login shells reuse the same supervisor.

Setup enables SSH through termux-services. A local dpkg diversion redirects
OpenSSH's packaged `sshd/down` file to `down.termux-config` so upgrades preserve
the service setting. Check it with `sv status sshd` in a Termux login shell.
Choosing to disable SSH during reset removes this diversion. Keeping SSH
retains it and the service boot script.

## Daily use

- New shells and `clear` show the current Wi-Fi IP from `wlan0`, with a
  Termux:API fallback. The banner reuses battery readings for 60 seconds.
  Once a reading expires, the banner waits for a new one and shows `N/A`
  if the request fails. Use `sys` to redraw the banner in an existing
  session or `syscheck` to request a live battery reading.
- `syscheck` warns about incomplete checks and lists each `*.dpkg-*` file
  under `$PREFIX/etc`. Review each file against its active config before
  moving an unwanted backup to `trash`. Use `trashres` to restore it.
- Bash caches Starship and zoxide initialization under
  `~/.cache/termux-config/`. To rebuild, remove `starship.bash` and
  `zoxide.bash` from that directory and open a new shell.
- `cup` checks packages, the Martian Mono font and Git repositories concurrently.
- `upp` upgrades packages after a successful refresh. `upfont`, `uprep` and
  `upc` update the font, shared clones and this checkout respectively.
- For shared clones, `cup` and `uprep` check the repository root, origin URL
  and tracking remote before fetching. If Git hits a conflict while restoring
  local edits, `upc` and `uprep` report failure. Check `git status` and
  `git stash list` in the affected checkout before resolving the conflict.
- `wpm add` binds SOCKS5 to `127.0.0.1` in the installed copy and leaves the
  source file untouched. If the source includes a SOCKS5 section, its port
  must match the requested port. Existing tunnels keep their settings.
- `upall` runs all four and lists failed steps. Update commands, setup and
  reset return a nonzero status on failure.
- Optional commands check their dependencies on use.
- In Neovim, Space then q quits with unsaved-change protection. Space then Q
  discards edits. Telescope loads on demand.
- `shell setup` uses a Shizuku export with `RISH_APPLICATION_ID`. It sets the
  ID in the installed copy and leaves the downloaded script untouched.

### Shared fonts

Setup and `upfont` copy Regular and Bold for both Martian Mono Nerd Font and
Martian Mono Nerd Font Mono to `~/storage/shared/Fonts/MartianMono/`. Other apps can
import these TTF files. Termux and Yearwall keep using the private Mono
Regular file.

`cup` checks all four copies. Run `upfont` to update them or restore missing
files. A different pre-existing or edited font is saved as `<filename>.bak`
before replacement. If that backup already exists, the updater keeps both
files and reports the conflict. Move one aside and retry. If shared storage
is unavailable, grant Termux storage access and rerun `upfont`.

## Reset

Removes configuration links and tools, restores available backups, and lets you choose whether to remove tunnels, wallpaper setup, and SSH startup. Packages must be uninstalled separately:

```bash
bash reset.sh
```

## Backups on repeated runs

Setup keeps one original per dotfile at `<path>.bak` and leaves correct links alone.
An existing backup, unrelated symlink or directory blocks replacement. Resolve
conflicts manually and rerun setup. Reset restores the original only when the
link points to this checkout. Setup and reset only manage profile and boot
scripts that match the current templates. They report conflicts and leave
other versions in place.
Setup uses Git's plain-text `store` helper only if no global helper is configured.
Reset uses records under `~/.config/termux-config-files/setup/` to undo Git values
added by setup. It leaves pre-existing helpers alone.

Reset checks clone identity and local Git state before and after confirmation.
It keeps directories with local changes, ignored or untracked files, stashes,
extra worktrees, or commits missing from locally fetched origin refs. A failed
Git check also keeps the directory.

Each WPM removal saves a private, verified copy in a unique directory under
`~/wpm-backups/`. A failed backup or shutdown keeps the service files and
config. Yearwall updates only its exact cron entry and stops on a read error.
Font checks verify the release, symlink and checksums. Reset leaves the shared
fonts, their backups and private update records in place for other apps.
To undo the export, remove the four shared TTF files and rename any backups
to their original names. Setup or `upfont` will export the fonts again.

## Tests

Run from the checkout on Linux or in Termux. The tests use temporary files,
local Git repositories and simulated services.

```bash
bash tests/backups.sh
bash tests/banner.sh
bash tests/installer.sh
bash tests/reliability.sh
bash tests/syscheck.sh
bash tests/updates.sh
bash tests/wpm.sh
```
