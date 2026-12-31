#!/usr/bin/env bash
# Exercise both entry points with real links and Git settings, no live services.
set -eu
cd "$(dirname "$0")/.."
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox/user" PREFIX="$sandbox/prefix"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
mkdir -p "$PREFIX/bin" "$PREFIX/etc/profile.d" "$HOME/storage/shared" "$sandbox/repo"
cp -R setup.sh reset.sh helpers home tools "$sandbox/repo/"
cd "$sandbox/repo"
mkdir -p data/wallpaper "$sandbox/ttf"
touch data/wallpaper/wallpaper.png "$HOME/.termux_authinfo" "$PREFIX/etc/profile.d/start-services.sh"
echo 'CLONE_REPOS=()' >> helpers/repo-list.sh
echo original > "$HOME/.bashrc"
for name in MartianMonoNerdFont{Mono,}-{Regular,Bold}.ttf; do
    printf '\000\001\000\000%s' "$name" > "$sandbox/ttf/$name"
done
tar -cJf "$sandbox/font.tar.xz" -C "$sandbox/ttf" .
curl() {
    if [[ $1 == -fsILo ]]; then echo https://github.com/ryanoasis/nerd-fonts/releases/tag/v1
    else cp "$sandbox/font.tar.xz" "${!#}"; fi
}
dpkg-query() { echo 'install ok installed'; }
pkg() { [[ $1 == update ]]; }
tldr() { :; }
termux-wallpaper() { :; }
sv-enable() { :; }
sv-disable() { :; }
sv() { echo 'run: sshd: (pid 123) 10s'; }
sleep() { :; }
dpkg-divert() {
    case $1 in
        --listpackage) echo LOCAL ;;
        --truename) if [[ -f $sandbox/divert ]]; then cat "$sandbox/divert"; else echo "$2"; fi ;;
        --local)
            case $5 in
                --add) echo "$4" > "$sandbox/divert" ;;
                --remove) rm "$sandbox/divert" ;;
            esac ;;
        *) return 1 ;;
    esac
}

# Source in subshells so mocks apply to every command, including on Android.
install_test() (set +eu; source setup.sh <<< y)
reset_test() (set +eu; source reset.sh <<< $'y\ny')
boot="$HOME/.termux/boot/10-services.sh"
mkdir -p "${boot%/*}"
printf '#!%s/bin/sh\nsource %s/etc/profile.d/start-services.sh\n' "$PREFIX" "$PREFIX" > "$boot"
# The boot task must stay attached and use the same supervisor as logins.
printf '#!%s\n' "$BASH" > "$PREFIX/bin/start-stop-daemon"
cat >> "$PREFIX/bin/start-stop-daemon" <<'EOF'
[[ $SVDIR == "$PREFIX/var/service" && $LOGDIR == "$PREFIX/var/log" ]] || exit 1
[[ $* == *"--pidfile $PREFIX/var/run/service-daemon.pid"* ]] || exit 1
[[ $* == *"--exec $PREFIX/bin/runsvdir -- $SVDIR" ]] || exit 1
[[ $* != *--background* && $* != *" -b "* ]] || exit 1
echo "$$" > "$HOME/boot-result"
EOF
chmod +x "$PREFIX/bin/start-stop-daemon"
install_test > "$sandbox/log"
[[ -x $boot ]]
sh "$boot" &
boot_pid=$!
wait "$boot_pid"
[[ $(<"$HOME/boot-result") == "$boot_pid" ]]
install_test >> "$sandbox/log"
[[ -L $HOME/.bashrc && $(<"$HOME/.bashrc.bak") == original ]]
[[ -L $PREFIX/bin/shell && -f $sandbox/divert && -L $HOME/.termux/font.ttf ]]
for name in MartianMonoNerdFont{Mono,}-{Regular,Bold}.ttf; do
    [[ ! -L $HOME/storage/shared/Fonts/MartianMono/$name ]]
    cmp "$sandbox/ttf/$name" "$HOME/storage/shared/Fonts/MartianMono/$name"
done
[[ $(git config --global --get-all credential.helper) == store ]]
reset_test >> "$sandbox/log"
[[ -f $HOME/storage/shared/Fonts/MartianMono/MartianMonoNerdFont-Bold.ttf ]]
[[ ! -e $sandbox/divert && ! -e $PREFIX/etc/profile.d/termux_config.sh ]]
[[ ! -L $PREFIX/bin/shell && $(<"$HOME/.bashrc") == original ]]
if git config --global --get credential.helper; then exit 1; fi

git config --global credential.helper store
echo mine > "$PREFIX/bin/shell"
echo personal > "$HOME/.termux/font.ttf"
termux-wallpaper() { [[ $* != *'-l' ]]; }
if install_test > "$sandbox/log" 2>&1; then exit 1; fi
grep -q 'Setup finished with 3 failure' "$sandbox/log"
[[ $(<"$PREFIX/bin/shell") == mine && $(<"$HOME/.termux/font.ttf") == personal ]]
ln -sf other "$PREFIX/bin/wpm"
echo edited >> "$PREFIX/etc/profile.d/termux_config.sh"
if reset_test > "$sandbox/log"; then exit 1; fi
grep -q 'Reset finished with 1 failure' "$sandbox/log"
grep -q edited "$PREFIX/etc/profile.d/termux_config.sh"
[[ $(readlink "$PREFIX/bin/wpm") == other && $(git config --global --get credential.helper) == store ]]

# Empty and subsequently edited values stay under user control.
source helpers/setup-state.sh
echo edited >> "$boot"
if _generated_file setup "$boot" _boot_text; then exit 1; fi
if _generated_file reset "$boot" _boot_text; then exit 1; fi
grep -q edited "$boot"
git config --global --unset credential.helper
_git_setting setup credential.helper store credential
git config --global credential.helper custom
_git_setting reset credential.helper store credential
[[ $(git config --global --get credential.helper) == custom ]]
_git_setting setup safe.directory "$sandbox" example.safe
_git_setting setup safe.directory "$sandbox" example.safe
_git_setting reset safe.directory "$sandbox" example.safe
if git config --global --get safe.directory; then exit 1; fi
echo 'Installer checks passed'
