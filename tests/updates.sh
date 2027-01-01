#!/usr/bin/env bash
# Exercise the real Git commands with disposable local remotes and no network.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" PREFIX="$tmp/prefix" TERMUX_CONFIG_PATH="$tmp/config"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_TERMINAL_PROMPT=0
mkdir -p "$HOME" "$PREFIX"
source helpers/colors-nord.sh
source helpers/printer.sh
source helpers/repo-list.sh
source helpers/updates.sh
git config --global user.name test
git config --global user.email test@example.org
origin=$tmp/source
git init -q "$origin"
echo base > "$origin/file"
git -C "$origin" add file
git -C "$origin" commit -qm base
git clone -q "$origin" "$TERMUX_CONFIG_PATH"
cp -R helpers "$TERMUX_CONFIG_PATH/"
repo="$HOME/my repos/source"
git clone -q "$origin" "$repo"
out=$tmp/output

# Neither command should fetch from an unrelated checkout at the expected path.
CLONE_REPOS=("$tmp/other/source.git|~/my repos")
_repo_entry "${CLONE_REPOS[0]}"
[[ $repo_path == "$repo" && $repo_name == source ]]
curl() { return 1; }
pkg() { return 1; }
for step in cup uprep; do
    if "$step" > "$out"; then exit 1; fi
    grep -q 'unexpected checkout' "$out"
    [[ ! -e $repo/.git/FETCH_HEAD ]]
done

# A matching origin does not authorize fetching a different tracking remote.
CLONE_REPOS=("$origin|~/my repos")
branch=$(git -C "$repo" branch --show-current)
git -C "$repo" remote add other "$origin"
git -C "$repo" config "branch.$branch.remote" other
if uprep > "$out"; then exit 1; fi
[[ ! -e $repo/.git/FETCH_HEAD ]]
git -C "$repo" config "branch.$branch.remote" origin

# Non-conflicting edits survive both update paths.
echo extra > "$origin/extra"
git -C "$origin" add extra
git -C "$origin" commit -qm extra
for path in "$repo" "$TERMUX_CONFIG_PATH"; do echo local > "$path/file"; done
upc > "$out" 2>&1
grep -q reload "$out"
uprep > "$out" 2>&1
grep -q 'Updated source' "$out"
for path in "$repo" "$TERMUX_CONFIG_PATH"; do
    [[ $(<"$path/file") == local && -f $path/extra ]]
done

# Git can return zero even though its autostash conflicted. Rechecking an
# already conflicted checkout must also fail when no commits remain to pull.
echo upstream > "$origin/file"
git -C "$origin" commit -qam conflict
for step in upc uprep upc uprep; do
    if "$step" > "$out" 2>&1; then exit 1; fi
    grep -q 'unresolved conflicts' "$out"
    if grep -Eq 'reload|Updated source|All repos up to date' "$out"; then exit 1; fi
done
for path in "$repo" "$TERMUX_CONFIG_PATH"; do
    [[ -n $(git -C "$path" ls-files -u) && $(git -C "$path" show 'stash@{0}:file') == local ]]
done
echo 'Git update checks passed'
