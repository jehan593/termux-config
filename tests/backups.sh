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

sv-disable() { return 0; }
for version in first latest; do
    mkdir "$HOME/test-wpm"
    echo "$version" > "$HOME/test.conf"
    _remove_wpm_tunnel test-wpm "$HOME" "$HOME"
done
[[ $(cat "$HOME/wpm-backups/test.conf") == latest ]]
[[ $(find "$HOME/wpm-backups" -mindepth 1 | wc -l) == 1 ]]
mkdir "$HOME/test-wpm"
echo pending > "$HOME/test.conf"
cp() { return 1; }
if _remove_wpm_tunnel test-wpm "$HOME" "$HOME"; then exit 1; else [[ $? == 2 ]]; fi
[[ -d "$HOME/test-wpm" && $(cat "$HOME/test.conf") == pending ]]
[[ $(cat "$HOME/wpm-backups/test.conf") == latest ]]
