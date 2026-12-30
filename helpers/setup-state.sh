# Shared installer/reset reporting and state kept outside the checkout.
_STATE="$HOME/.config/termux-config-files/setup"
_failures=()

_fail() {
    local message
    printf -v message "$@"
    _failures+=("$message")
    printfc "$RED" "%s" "$message"
}

_finish() {
    local message
    if (( ${#_failures[@]} )); then
        printfc "$RED" "\n%s finished with %d failure(s)" "$1" "${#_failures[@]}"
        for message in "${_failures[@]}"; do printfc "$RED" "  - %s" "$message"; done
        return 1
    fi
    printfc "$GREEN" "\n%s complete! Run exit and relaunch Termux." "$1"
}

# Never source a pre-existing script just because it has the expected name.
_profile_text() {
    printf '# Global Configuration Path Environment Variable\nexport TERMUX_CONFIG_PATH=%q\n' "$CONFIG_PATH"
}

_boot_text() {
    printf '#!%s/bin/sh\n' "$PREFIX"
    cat <<'BOOT'
# Use the termux-services pidfile so login shells reuse this supervisor.
# Keep runsvdir attached to the boot task. Android can freeze detached
# services once the last Termux task finishes.
export SVDIR="$PREFIX/var/service"
export LOGDIR="$PREFIX/var/log"
mkdir -p "$PREFIX/var/run" || exit 1
exec "$PREFIX/bin/start-stop-daemon" --start --quiet --oknodo --make-pidfile \
    --pidfile "$PREFIX/var/run/service-daemon.pid" --chdir "$PREFIX" \
    --exec "$PREFIX/bin/runsvdir" -- "$SVDIR"
BOOT
}

_legacy_text() {
    case $1 in
        _boot_text) printf '#!%s/bin/sh\nsource %s/etc/profile.d/start-services.sh\n' "$PREFIX" "$PREFIX" ;;
        _profile_text) printf '# Global Configuration Path Environment Variable\nexport TERMUX_CONFIG_PATH="%s"\n' "$CONFIG_PATH" ;;
        *) return 1 ;;
    esac
}

# Migrate only an exact match for a previous template, including final newline.
_generated_file() {
    local action=$1 dest=$2 generator=$3 tmp replace=0
    if [[ -e $dest || -L $dest ]]; then
        [[ -f $dest && ! -L $dest ]] || return 1
        if ! "$generator" | cmp -s - "$dest"; then
            _legacy_text "$generator" | cmp -s - "$dest" || return 1
            replace=1
        fi
        if [[ $action == reset ]]; then rm -- "$dest"; return; fi
        if (( ! replace )); then [[ -x $dest ]]; return; fi
    fi
    [[ $action == setup ]] || return 0
    mkdir -p "${dest%/*}" || return 1
    tmp=$(mktemp "$dest.XXXXXXXX") || return 1
    if "$generator" > "$tmp" && chmod 755 "$tmp"; then
        if (( replace )); then
            _legacy_text "$generator" | cmp -s - "$dest" && mv -fT "$tmp" "$dest" && return 0
        elif mv -nT "$tmp" "$dest" && [[ ! -e $tmp ]]; then
            return 0
        fi
    fi
    rm -f "$tmp"
    return 1
}

# Record only values we actually added. A pre-existing store helper or
# safe.directory is the user's, even if it matches our default.
_git_setting() {
    local action=$1 key=$2 value=$3 marker="$_STATE/$4" values rc=0
    values=$(git config --global --get-all "$key") || rc=$?
    (( rc <= 1 )) || return 1
    [[ ! -L $_STATE && ! -L $marker ]] || return 1
    if [[ $action == setup ]]; then
        [[ -f $marker ]] && return 0
        if [[ $key == credential.helper ]]; then
            (( rc == 1 )) || return 0
        elif grep -Fxq -- "$value" <<< "$values"; then
            return 0
        fi
        mkdir -p "$_STATE" && git config --global --add "$key" "$value" &&
            printf '%s\n' "$value" > "$marker"
    elif [[ -f $marker ]]; then
        [[ $(<"$marker") == "$value" ]] || return 1
        if [[ $key == credential.helper && $values == "$value" ]] ||
           [[ $key == safe.directory && $(grep -Fxc -- "$value" <<< "$values") == 1 ]]; then
            git config --global --fixed-value --unset "$key" "$value" || return 1
        fi
        rm -- "$marker"
    fi
}

# OpenSSH ships an empty runit 'down' file on every upgrade. Divert just
# that package file so sv-enable and sv-disable retain control of autostart.
_sshd_diversion() {
    local action=$1 down="$PREFIX/var/service/sshd/down" target
    local owner diverted="$down.termux-config"
    target=$(dpkg-divert --truename "$down") || return 1
    if [[ $target == "$diverted" ]]; then
        owner=$(dpkg-divert --listpackage "$down") && [[ $owner == LOCAL ]] || return 1
    fi
    if [[ $action == setup ]]; then
        [[ $target == "$diverted" ]] && return 0
        [[ $target == "$down" && ! -e $diverted && ! -L $diverted ]] || return 1
        dpkg-divert --local --no-rename --divert "$diverted" --add "$down"
    elif [[ $target == "$diverted" ]]; then
        dpkg-divert --local --no-rename --divert "$diverted" --remove "$down" || return 1
        if [[ -f $diverted && ! -L $diverted && ! -s $diverted ]]; then
            rm -- "$diverted"
        fi
    fi
}

_enable_ssh() {
    local i status
    [[ -f $PREFIX/etc/profile.d/start-services.sh ]] || return 1
    source "$PREFIX/etc/profile.d/start-services.sh" || return 1
    for ((i=0; i<10; i++)); do
        if sv-enable sshd >/dev/null 2>&1 && [[ ! -e $SVDIR/sshd/down ]]; then
            sleep 1
            status=$(sv status sshd) && [[ $status == "run: sshd:"* ]] && return 0
        fi
        sleep 1
    done
    return 1
}
