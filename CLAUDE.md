# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A personal Termux (Android terminal emulator) dotfiles/config repo. Pure bash, no build system, no project package manager. Everything runs on-device inside Termux (`$PREFIX` = `/data/data/com.termux/files/usr`), not on a normal Linux host — many commands here (`termux-wallpaper`, `termux-setup-storage`, `sv`/`sv-enable` from `termux-services`, `am broadcast`, `cmd package`) only exist in that environment and cannot be run or tested from a regular shell.

## Commands

Follow [AGENTS.md](AGENTS.md) for project rules and review priorities.
Never add or retain backward-compatibility code for superseded implementations.
Keep one-time migrations outside the repository.
Run `bash -n` for each changed script and run the offline checks listed in
[README.md](README.md). Setup and reset affect the live device.

## Architecture

**Two-layer script structure:**
- `helpers/*.sh` — sourced libraries, never executed directly. Each helper is named after what it backs (e.g. `wpm-helper.sh` backs `tools/wpm.sh`) and its functions are prefixed `_` (e.g. `_remove_wpm_tunnel`). Helpers are shared between a `tools/*.sh` script and `reset.sh`, so the removal logic lives in exactly one place. Helpers are silent: they communicate via return codes and result variables (`_MISSING_DEPS`, `_DOT_LINKED`, ...) while callers own all colored output — necessary because `setup.sh`/`reset.sh` and `.bashrc`/`tools/*` use different palettes.
- `tools/*.sh` — user-facing CLIs. `setup.sh` symlinks every file under `tools/` into `$PREFIX/bin/<name>` (stripping `.sh`), so `tools/wpm.sh` becomes the `wpm` command, etc. Each follows the same `case "$1" in ...) ;; esac` subcommand-router pattern with a bare `_test_dependencies` guard near the top.

**Two color palettes, chosen by what's running when:**
- `helpers/colors-standard.sh` (plain ANSI codes) — used only by `setup.sh`/`reset.sh`, since those run before the Nord Termux theme is symlinked in (or after it's torn down).
- `helpers/colors-nord.sh` (truecolor escapes matching the Nord palette) — used by everything else (`.bashrc`, `tools/*.sh`), which only run once the Nord theme is already active.

All colored output goes through `printfc` (`helpers/printer.sh`): `printfc "$COLOR" "fmt" args...` (newline) or `printfc -n "$COLOR" "fmt" args...` (no newline, e.g. inline prompts).

**Config path propagation:** `setup.sh` writes `TERMUX_CONFIG_PATH` into `$PREFIX/etc/profile.d/termux_config.sh` so it's available system-wide (every new shell, and scripts invoked outside an interactive shell like boot scripts and `sv` services). Every `tools/*.sh` script sources its helpers via `$TERMUX_CONFIG_PATH/helpers/...`, not a relative path — so they only work correctly after `setup.sh` has run once.

**Dotfile linking (`setup.sh` step 2):** Setup and reset share `_dotfile_sources` in `helpers/dotfiles-helper.sh`. Keep backup and restore behavior in sync with README.md and tests/backups.sh. The setup-state helper handles Git settings, the SSH diversion, generated files and exit status.

**reset.sh mirrors setup.sh's side effects in reverse**, feature by feature (symlinks → boot scripts/binaries → env var → wpm tunnels → yearwall → font cache → trash → services → nvim). Several teardown steps are interactive opt-outs (wpm tunnels, yearwall, trash, SSH); if the user opts out, `reset.sh` sets a `kept_*` flag so the final "packages you can manually uninstall" summary and the shared boot-services script (`~/.termux/boot/10-services.sh`) aren't removed out from under a still-active feature. When adding a new feature with its own teardown, follow this pattern — add a `kept_<feature>` flag and account for it in the boot-script-cleanup and final-summary sections.

**Runtime-generated state** lives under `~/.config/termux-config-files/<tool>/` (e.g. `wpm/<name>.conf` proxy configs, `yearwall/yearwall_update.sh`), separate from the repo itself — never commit or assume the presence of anything there.

### Tool-specific notes

- **`tools/wpm.sh` (`wpm`)** — manages wireproxy SOCKS5 tunnels as `runit` services (`$PREFIX/var/service/<name>-wpm`), each backed by a config at `~/.config/termux-config-files/wpm/<name>.conf`. Subcommands: `add <name> <conf> <port>`, `rm`, `start`/`stop`/`restart` (fzf multi-select), `ls`, `refresh`.
- **`tools/yearwall.sh` (`yearwall`)** — generates a lock-screen wallpaper showing year-progress as a dot grid via ImageMagick (`magick`), scheduled daily through `cronie`, re-applied on boot, and caught up via a `profile.d` drop-in (`$PREFIX/etc/profile.d/yearwall-catchup.sh`) that regenerates it on the next opened session if cron missed midnight (device off / Termux not running). Subcommands: `setup`, `status`, `rm`.

### `.bashrc` (`home/.bashrc`)

Sourced live via symlink. Initialize Starship and zoxide only in interactive
shells and cache their scripts by binary identity. Keep Starship's timing hooks.
Keep optional tools local to the commands that use them. `sys` reads the
live Wi-Fi IP and refreshes battery data synchronously after 60 seconds.
Serialize banner and syscheck Termux:API calls with `api.lock` and
keep file redirects to bound timeout waits. The update commands
live in `helpers/updates.sh`. Keep independent checks concurrent, refresh the
package list only once per upgrade and preserve failures in the exit status.
