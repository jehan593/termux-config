#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" PREFIX="$tmp/prefix" TERMUX_CONFIG_PATH="$PWD"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$HOME/.gitconfig" GIT_TERMINAL_PROMPT=0
mkdir -p "$HOME" "$PREFIX/bin"
source helpers/repo-list.sh
source helpers/printer.sh
source helpers/colors-nord.sh
source helpers/font.sh
source helpers/updates.sh
source helpers/yearwall-helper.sh

fails() {
    if "$@"; then echo "Unexpected success: $*" >&2; exit 1; fi
}

# Use real Git metadata, including a symlink like ~/storage/shared.
origin=$tmp/source
git init -q "$origin"
echo original > "$origin/file"
echo '*.ignored' > "$origin/.gitignore"
git -C "$origin" add .
git -C "$origin" -c user.name=test -c user.email=test@example.org commit -qm init
mkdir -p "$tmp/storage/github"
ln -s "$tmp/storage" "$HOME/shared"
repo=$HOME/shared/github/source
git clone --no-hardlinks -q "$origin" "$repo"
_repo_removal_check "$repo" "$origin"
fails _repo_removal_check "$repo" wrong
for file in untracked a.ignored; do
    touch "$repo/$file"
    fails _repo_removal_check "$repo" "$origin"
    rm "$repo/$file"
done
echo edit >> "$repo/file"
fails _repo_removal_check "$repo" "$origin"
git -C "$repo" -c user.name=test -c user.email=test@example.org stash -q
fails _repo_removal_check "$repo" "$origin"
git -C "$repo" stash pop -q
git -C "$repo" -c user.name=test -c user.email=test@example.org commit -qam edit
fails _repo_removal_check "$repo" "$origin"
echo 'Repository checks passed'

(
    cron="$tmp/cron"
    echo '0 2 * * * /other/yearwall_update.sh' > "$cron"
    crontab() {
        case $1 in
            -l) cat "$cron" ;;
            -) cat > "$cron" ;;
        esac
    }
    _yearwall_schedule setup /managed/yearwall_update.sh
    _yearwall_schedule setup /managed/yearwall_update.sh
    [[ $(wc -l < "$cron") == 2 ]]
    _yearwall_schedule status /managed/yearwall_update.sh
    _yearwall_schedule remove /managed/yearwall_update.sh
    [[ $(<"$cron") == '0 2 * * * /other/yearwall_update.sh' ]]
    crontab() {
        if [[ $1 == -l ]]; then echo 'permission denied' >&2; return 1; fi
        touch "$tmp/wrote"
    }
    touch "$tmp/yearwall_update.sh"
    fails _yearwall_schedule setup /managed/yearwall_update.sh
    fails _remove_yearwall_setup "$tmp" "$tmp/boot" "$tmp/png" "$tmp/profile"
    [[ ! -e $tmp/wrote && -e $tmp/yearwall_update.sh ]]
    crontab() {
        if [[ $1 == -l ]]; then echo "no crontab for $(id -un)" >&2; return 1; fi
        cat > "$cron"
    }
    _yearwall_schedule setup /managed/yearwall_update.sh
    [[ $(<"$cron") == '0 0 * * * /managed/yearwall_update.sh' ]]
)
echo 'Yearwall checks passed'

(
    _font_remote_tag() { echo v1; }
    asset=$tmp/asset
    curl() { cp "$asset" "${!#}"; }
    mkdir "$tmp/ttf"
    printf '\000\001\000\000fake-font' > "$tmp/ttf/${_FONT_FILE##*/}"
    tar -cJf "$tmp/asset" -C "$tmp/ttf" .
    _font_setup
    _font_check && exit 1
    [[ -L $_FONT_DEST ]]
    rm "$_FONT_FILE"
    _font_check
    _font_setup
    echo modified > "$_FONT_FILE"
    _font_check
    _font_setup
    [[ $(<"$_FONT_FILE.bak") == modified ]]
    _font_valid
    _font_remote_tag() { echo v2; }
    curl() { return 1; }
    fails _font_setup
    _font_current v1
    rm "$_FONT_DEST"
    echo personal > "$_FONT_DEST"
    _font_check
    fails _font_setup
    [[ $(<"$_FONT_DEST") == personal ]]
)
echo 'Font checks passed'

(
    CLONE_REPOS=("$origin|~/shared/github")
    git() { return 1; }
    timeout() { shift 3; "$@"; }
    curl() { return 1; }
    pkg() { return 1; }
    apt() { touch "$tmp/apt"; return 1; }
    for step in cup upp uprep upc upall; do
        fails "$step" > "$tmp/out" 2>&1
        if grep -iq 'up to date' "$tmp/out"; then exit 1; fi
    done
    grep -q 'Failed update steps: upp upfont uprep upc' "$tmp/out"
    [[ ! -e $tmp/apt ]]
    pkg() { return 0; }
    fails upp
    apt() { [[ $1 == list ]]; }
    fails upp
    apt() { return 0; }
    upp
    unset -f git timeout
    _git_behind_status "$repo" | grep -qx 0
    uprep
    echo update >> "$origin/file"
    git -C "$origin" -c user.name=test -c user.email=test@example.org commit -qam update
    _git_behind_status "$repo" | grep -qx 1
) >/dev/null
echo 'Update checks passed'

# No optional commands installed. Only the picker should refuse to run.
(
    export PATH="$PREFIX/bin"
    source home/.bashrc
    source home/.bashrc
    [[ $PATH == "$PREFIX/bin" ]]
    declare -F upall >/dev/null
    fails inst 2>/dev/null
)
(
    # Noninteractive sourcing keeps helpers available without running either
    # prompt tool. Keep Starship's timing hooks on both cold and warm starts.
    export PATH="$PREFIX/bin:$PATH"
    for tool in starship zoxide; do
        printf '#!%s\n' "$BASH" > "$PREFIX/bin/$tool"
        cat >> "$PREFIX/bin/$tool" <<'MOCK'
echo "${0##*/}" >> "$HOME/calls"
case $* in
    'init bash --print-full-init') echo 'PS0=starship_preexec_ps0; STARSHIP_START_TIME=123; star_loaded=yes' ;;
    'init bash') echo 'zo_loaded=yes' ;;
    *) exit 1 ;;
esac
MOCK
        chmod +x "$PREFIX/bin/$tool"
    done
    source home/.bashrc
    [[ ! -e $HOME/calls ]]
    _init_prompt
    [[ $PS0 == starship_preexec_ps0 && $STARSHIP_START_TIME == 123 ]]
    unset star_loaded zo_loaded PS0 STARSHIP_START_TIME
    _init_prompt
    [[ $star_loaded == yes && $zo_loaded == yes && $(wc -l < "$HOME/calls") == 2 ]]
    [[ $PS0 == starship_preexec_ps0 && $STARSHIP_START_TIME == 123 ]]
    echo '# changed' >> "$PREFIX/bin/starship"
    _init_prompt
    [[ $(wc -l < "$HOME/calls") == 3 ]]
    echo '# changed' >> "$PREFIX/bin/zoxide"
    _init_prompt
    [[ $(wc -l < "$HOME/calls") == 4 ]]
    export _ZO_ECHO=1
    _init_prompt
    [[ $(wc -l < "$HOME/calls") == 5 ]]
)
echo 'Shell startup checks passed'
