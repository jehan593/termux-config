#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
source helpers/dotfiles-helper.sh
source helpers/wpm-helper.sh
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/user"
repo="$sandbox/repo"
mkdir -p "$HOME" "$repo/home"
touch "$repo/home/.rc" "$repo/home/.rc.bak" "$repo/home/.rc.bak.1" "$repo/home/.rc~"
echo original > "$HOME/.rc"
for cycle in 1 2 3; do
    _link_dotfiles "$repo"
    _link_dotfiles "$repo"
    [[ ${#_DOT_LINKED[@]} == 0 && -L "$HOME/.rc" ]]
    [[ $(cat "$HOME/.rc.bak") == original ]]
    [[ $(find "$HOME" -mindepth 1 | wc -l) == 2 ]]
    _unlink_dotfiles "$repo"
    _unlink_dotfiles "$repo"
    [[ $(cat "$HOME/.rc") == original && ! -e "$HOME/.rc.bak" ]]
done
echo older > "$HOME/.rc.bak"
_link_dotfiles "$repo"
_unlink_dotfiles "$repo"
[[ $(cat "$HOME/.rc") == original && $(cat "$HOME/.rc.bak") == older ]]
ln -sf unrelated "$HOME/.rc"
_unlink_dotfiles "$repo"
[[ $(readlink "$HOME/.rc") == unrelated ]]

rm "$HOME/.rc" "$HOME/.rc.bak"
echo original > "$HOME/.rc"
ln() { return 1; }
if _link_dotfiles "$repo"; then exit 1; fi
unset -f ln
[[ $(cat "$HOME/.rc") == original && ! -e $HOME/.rc.bak ]]

sv-disable() { touch "$HOME/$1/down"; }
sv() { echo "down: $2: 1s"; }
mkdir "$HOME/wpm-backups"
echo personal > "$HOME/wpm-backups/test.conf"
for version in first latest; do
    mkdir "$HOME/test-wpm"
    _wpm_runner "$HOME/test.conf" > "$HOME/test-wpm/run"
    echo "$version" > "$HOME/test.conf"
    _remove_wpm_tunnel test-wpm "$HOME" "$HOME"
    [[ $(<"$_WPM_BACKUP") == "$version" && $(stat -c %a "$_WPM_BACKUP") == 600 ]]
    [[ ! -e $HOME/test-wpm && ! -e $HOME/test.conf ]]
done
[[ $(<"$HOME/wpm-backups/test.conf") == personal ]]
[[ $(find "$HOME/wpm-backups" -name test.conf | wc -l) == 3 ]]
mkdir "$HOME/test-wpm"
echo pending > "$HOME/test.conf"
echo unmanaged > "$HOME/test-wpm/run"
if _remove_wpm_tunnel test-wpm "$HOME" "$HOME"; then exit 1; fi
_wpm_runner "$HOME/test.conf" > "$HOME/test-wpm/run"
cp() { return 1; }
if _remove_wpm_tunnel test-wpm "$HOME" "$HOME"; then exit 1; else [[ $? == 2 ]]; fi
unset -f cp
cmp() { [[ $2 == "$HOME/test-wpm/run" || $3 == "$HOME/test-wpm/run" ]]; }
if _remove_wpm_tunnel test-wpm "$HOME" "$HOME"; then exit 1; else [[ $? == 2 ]]; fi
unset -f cmp
sv-disable() { return 1; }
if _remove_wpm_tunnel test-wpm "$HOME" "$HOME"; then exit 1; fi
[[ -d $HOME/test-wpm && $(<"$HOME/test.conf") == pending ]]
sv-disable() { touch "$HOME/$1/down"; }
sv() { echo "run: $2: 2s"; }
if _remove_wpm_tunnel test-wpm "$HOME" "$HOME"; then exit 1; fi
sv() { echo "down: $2: 1s"; }
sv-disable() { echo changed > "$HOME/test.conf"; }
if _remove_wpm_tunnel test-wpm "$HOME" "$HOME"; then exit 1; fi
[[ -d $HOME/test-wpm && $(<"$HOME/test.conf") == changed && $(<"$_WPM_BACKUP") == pending ]]
echo 'Backup checks passed'
