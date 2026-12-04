# ==============================================================================
# TERMINAL CONFIGURATION (Nord Aesthetic)
# ==============================================================================
source "$TERMUX_CONFIG_PATH/helpers/colors-nord.sh"
source "$TERMUX_CONFIG_PATH/helpers/printer.sh"
source "$TERMUX_CONFIG_PATH/helpers/dep-checker.sh"
source "$TERMUX_CONFIG_PATH/helpers/repo-list.sh"

if ! _test_dependencies "starship" "zoxide" "nvim" "fzf" "fd" "trash-put" "trash-empty" "termux-open-url" "exiftool"; then
    printfc "$NORD_RED" "Missing dependencies: %s" "${_MISSING_DEPS[*]}"
    printfc "$NORD_RED" "Skipping shell configuration. Run setup.sh to install missing dependencies."
    unset PROMPT_COMMAND
    PS1='\u@\h:\w\$ '
    return 1
fi

# --- History Settings ---
HISTSIZE=10000
HISTFILESIZE=20000
HISTCONTROL=ignoredups:erasedups
shopt -s histappend

# --- Default Editor ---
export EDITOR=nvim

# Shared runtime cache (sys battery/IP data, starship init script, ...)
_SYS_CACHE_DIR="$HOME/.cache/termux-config"
_SYS_CACHE="$_SYS_CACHE_DIR/sys"
_SYS_TTL=60

# --- Shell Prompt ---

# starship's init script costs a process spawn on every shell start. Its
# output is deterministic for a given starship version, so cache it keyed by
# version — a starship upgrade regenerates automatically, and any cache
# problem falls back to the direct eval. Use --print-full-init: plain
# `init bash` only emits a one-line bootstrap that would still spawn starship
# on every shell start, making the cache pointless.
_init_starship_cached() {
    local ver cache_file
    ver=$(starship --version 2>/dev/null | awk 'NR==1 {print $2}')
    if [ -n "$ver" ]; then
        cache_file="$_SYS_CACHE_DIR/starship-$ver-full.bash"
        if [ ! -s "$cache_file" ]; then
            mkdir -p "$_SYS_CACHE_DIR"
            starship init bash --print-full-init > "$cache_file" 2>/dev/null || rm -f "$cache_file"
        fi
        if [ -s "$cache_file" ]; then
            source "$cache_file"
            return
        fi
    fi
    eval "$(starship init bash)"
}
_init_starship_cached
eval "$(zoxide init bash)"

# --- System Functions ---

# Battery and IP come from the Termux:API app (hundreds of ms up to seconds per
# call), and sys runs on every shell start and every 'clear'. Cache both with a
# short TTL and refresh the two queries in parallel when the cache expires.
# (_SYS_CACHE_DIR / _SYS_TTL are defined in the shell prompt section above.)

_sys_refresh() {
    mkdir -p "$_SYS_CACHE_DIR"
    # File redirects, NOT pipes: `timeout` kills the CLI after N seconds, but
    # a lingering termux-am child can hold a pipe open and stall command
    # substitution for tens of seconds. With a file redirect the command
    # returns as soon as `timeout` fires. The two calls stay sequential —
    # concurrent termux-api calls clobber each other's result.
    local batt_file="$_SYS_CACHE_DIR/.batt"
    timeout 4 termux-battery-status 2>/dev/null > "$batt_file"

    local batt_pct batt_state
    eval "$(awk -F'[:,]' '
        /percentage/ { gsub(/ /,"",$2); print "batt_pct=" $2 }
        /status/     { gsub(/[" ]/,"",$2); print "batt_state=" $2 }
    ' "$batt_file")"
    local batt_status="N/A"
    if [ -n "$batt_pct" ]; then
        batt_status="${batt_pct}% (${batt_state,,})"
        printf '%s\n%s\n' "$(date +%s)" "$batt_status" > "$_SYS_CACHE"
    else
        rm -f "$_SYS_CACHE"
    fi
    rm -f "$batt_file"
}

sys() {
    # 1. Data Gathering — cheap local calls only. The package count greps
    #    dpkg's status file directly instead of spawning the dpkg binary.
    local pkg_count=$(grep -c '^Package:' "$PREFIX/var/lib/dpkg/status" 2>/dev/null)
    local ker=$(uname -r | cut -d'-' -f1)
    local cuser=$(whoami)
    local mem=$(free -h | awk '/^Mem:/ {print $3 " / " $2}')
    local uptime_str=$(uptime -p | sed 's/up //')
    local storage=$(df -h /data 2>/dev/null | awk 'NR==2{print $3 " / " $2 " (" $5 " used)"}')

    # 2. Battery — use the cache when it is younger than _SYS_TTL.
    local cache_ok=0
    if [ -f "$_SYS_CACHE" ]; then
        local cache_ts=$(head -n1 "$_SYS_CACHE")
        case "$cache_ts" in
            ''|*[!0-9]*) ;;
            *) (( $(date +%s) - cache_ts < _SYS_TTL )) && cache_ok=1 ;;
        esac
    fi
    [ "$cache_ok" = 1 ] || _sys_refresh

    local -a cache=()
    [ -f "$_SYS_CACHE" ] && mapfile -t cache < "$_SYS_CACHE"
    local batt_status="${cache[1]:-N/A}"

    # 3. Local IP — read live on every run so network changes show immediately.
    mkdir -p "$_SYS_CACHE_DIR"
    local ip_file="$_SYS_CACHE_DIR/.ip"
    timeout 2 termux-wifi-connectioninfo 2>/dev/null > "$ip_file"
    local ip_addr=$(grep -i '"ip"' "$ip_file" | awk -F'"' '{print $4}' | grep -v '^0')
    rm -f "$ip_file"
    [ -z "$ip_addr" ] && ip_addr="-"

    # 4. Formatting and Output
    printfc "$NORD_SNOW_1" "\n%s  %-12s %s" "󰩟" "Local IP"   "$ip_addr"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" ""  "User"       "$cuser"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" "󱑎" "Uptime"     "$uptime_str"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" "󰟾" "Kernel"     "$ker"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" "󰍛" "Memory"     "$mem"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" "󰋊" "Storage"    "$storage"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" "󰏖" "Packages"   "$pkg_count"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" "󱊟" "Battery"    "$batt_status"
    printfc "$NORD_SNOW_1" "%s  %-12s %s" ""  "Shell"      "Bash ${BASH_VERSION%%(*}"

    echo ""
}

_syscheck_row() {
    local level="$1" label="$2" value="$3" color icon
    case "$level" in
        ok)   color="$NORD_GREEN";  icon="✓" ;;
        warn) color="$NORD_YELLOW"; icon="!"; warn=$((warn + 1)) ;;
        bad)  color="$NORD_RED";    icon="✗"; bad=$((bad + 1)) ;;
        *)    color="$NORD_SNOW_1"; icon="·" ;;
    esac
    printfc "$color" "  %s  %-14s %s" "$icon" "$label" "$value"
}

syscheck() {
    local bad=0 warn=0 pct mnt avail used count
    local batt_file="$_SYS_CACHE_DIR/.syscheck-batt"
    local bpct bstate bhealth btemp mt mu st su mpct

    mkdir -p "$_SYS_CACHE_DIR"

    printfc "$NORD_BLUE" "\n>Storage"
    while read -r pct mnt avail; do
        used=${pct%\%}
        if (( used >= 95 )); then
            _syscheck_row bad "$mnt" "$pct used · $avail free"
        elif (( used >= 85 )); then
            _syscheck_row warn "$mnt" "$pct used · $avail free"
        else
            _syscheck_row ok "$mnt" "$pct used · $avail free"
        fi
    done < <(df -h /data 2>/dev/null | awk 'NR==2 {print $5, "/data", $4}')

    printfc "$NORD_BLUE" "\n>Memory"
    read -r mt mu < <(free -m | awk '/^Mem:/ {print $2, $3}')
    read -r st su < <(free -m | awk '/^Swap:/ {print $2, $3}')
    if (( mt > 0 )); then
        mpct=$(( mu * 100 / mt ))
        if (( mpct >= 90 )); then
            _syscheck_row warn "RAM" "$mpct% used · $mu / $mt MiB"
        else
            _syscheck_row ok "RAM" "$mpct% used · $mu / $mt MiB"
        fi
    else
        _syscheck_row warn "RAM" "could not read memory info"
    fi
    _syscheck_row info "Swap" "$su / ${st:-0} MiB used"

    printfc "$NORD_BLUE" "\n>Battery"
    timeout 4 termux-battery-status 2>/dev/null > "$batt_file"
    if [ -s "$batt_file" ]; then
        bpct=$(awk -F'[:,]' '/percentage/ {gsub(/ /,"",$2); print $2}' "$batt_file")
        bstate=$(awk -F'"' '/"status"/ {print tolower($4)}' "$batt_file")
        bhealth=$(awk -F'"' '/"health"/ {print $4}' "$batt_file")
        btemp=$(awk -F'[:,]' '/temperature/ {gsub(/ /,"",$2); print $2}' "$batt_file")
        _syscheck_row ok "Charge" "${bpct}% · $bstate"
        if [[ "$bhealth" == GOOD ]]; then
            _syscheck_row ok "Health" "${bhealth,,}"
        else
            _syscheck_row warn "Health" "${bhealth:-unknown}"
        fi
        if [[ -n "$btemp" ]]; then
            btemp=${btemp%.*}
            if (( btemp >= 45 )); then
                _syscheck_row bad "Temperature" "$btemp°C"
            elif (( btemp >= 40 )); then
                _syscheck_row warn "Temperature" "$btemp°C"
            else
                _syscheck_row ok "Temperature" "$btemp°C"
            fi
        fi
    else
        _syscheck_row warn "Battery" "unavailable (is termux-api installed?)"
    fi
    rm -f "$batt_file"

    printfc "$NORD_BLUE" "\n>System"
    count=$(find "$PREFIX/etc" -name '*.dpkg-*' 2>/dev/null | wc -l)
    if (( count > 0 )); then
        _syscheck_row warn "Config" "$count old config backup(s) (*.dpkg-old), review or delete"
    else
        _syscheck_row ok "Config" "no leftover files"
    fi

    printfc "$NORD_POLAR_4" "\n──────────────────────────────────────────────"
    if (( bad == 0 && warn == 0 )); then
        printfc "$NORD_GREEN" "  ✓  All checks passed"
    elif (( bad == 0 )); then
        printfc "$NORD_YELLOW" "  !  %d warning(s)" "$warn"
    else
        printfc "$NORD_RED" "  ✗  %d problem(s), %d warning(s)" "$bad" "$warn"
    fi
    echo ""
}

# --- Upgradable Package List (shared by cup and upp) ---

# Echoes one line per upgradable package in apt's format:
#   name/repo newversion arch [upgradable from: oldversion]
# Run 'pkg update' first for fresh data.
_upgradable_pkgs() {
    apt list --upgradable 2>/dev/null | grep '\[upgradable'
}

# Prints the list as "name [old → new]" plus a summary line.
_print_upgradable() {
    local upgradable="$1"
    if [ -z "$upgradable" ]; then
        printfc "$NORD_GREEN" "Up to date."
        return 0
    fi

    printf '%s\n' "$upgradable" | while read -r line; do
        [[ -z "$line" ]] && continue
        local pkg="${line%%/*}"
        local rem="${line#*/}"
        rem="${rem#* }"
        local new_ver="${rem%% *}"
        local old_ver="$(printf '%s' "$line" | sed 's/.*from: //; s/]$//')"
        printfc -n "$NORD_YELLOW" "%s  " "$pkg"
        printfc "$NORD_SNOW_1" "[%s → %s]" "$old_ver" "$new_ver"
    done

    local count=$(printf '%s\n' "$upgradable" | grep -c '\[upgradable')
    printfc "$NORD_YELLOW" "\n%s update(s) available." "$count"
}

cup() {
    source "$TERMUX_CONFIG_PATH/helpers/font.sh"

    # The two quick checks run detached while the slow 'pkg update' runs.
    # They must NOT be plain background jobs of this shell: an interactive
    # shell prints job-control noise ("[1] 1234", "Exit 1") for those, and
    # `set +m` does not reliably suppress it. Launching the job inside a
    # subshell that exits immediately orphans it silently; cup polls for the
    # result files below.
    local check_dir="$_SYS_CACHE_DIR/cup.$$"
    mkdir -p "$check_dir"
    local font_rc_file="$check_dir/font-rc" git_file="$check_dir/git" repos_file="$check_dir/repos" done_file="$check_dir/done"
    local entry repo_url repo_dest repo_path repo_name
    (
        {
            _font_check > /dev/null 2>&1
            echo $? > "$font_rc_file"
            git -C "$TERMUX_CONFIG_PATH" fetch --quiet 2>/dev/null
            git -C "$TERMUX_CONFIG_PATH" rev-list --count 'HEAD..@{u}' 2>/dev/null > "$git_file"
            : > "$repos_file"
            for entry in "${CLONE_REPOS[@]}"; do
                IFS='|' read -r repo_url repo_dest <<< "$entry"
                repo_path="${repo_dest/#\~/$HOME}"
                repo_name="${repo_url##*/}"
                repo_name="${repo_name%.git}"
                [ -d "$repo_path/$repo_name/.git" ] || continue
                _git_behind_status "$repo_path/$repo_name" "$repo_name" >> "$repos_file"
            done
            echo done > "$done_file"
        } &
    ) > /dev/null 2>&1

    printfc "$NORD_BLUE" "\n>Packages"
    if ! pkg update -y -o Dpkg::Use-Pty=0 > /dev/null 2>&1; then
        printfc "$NORD_RED" "Could not refresh the package list. Showing saved results."
    fi
    _print_upgradable "$(_upgradable_pkgs)"

    # Collect the detached checks; capped so a hung check can't stall cup.
    local waited=0
    while [ ! -f "$done_file" ] && [ "$waited" -lt 150 ]; do
        sleep 0.1
        waited=$((waited + 1))
    done

    printfc "$NORD_BLUE" "\n>Martian Mono Font"
    local font_rc=2
    [ -s "$font_rc_file" ] && font_rc=$(<"$font_rc_file")
    case "$font_rc" in
        0)  printfc "$NORD_YELLOW" "Update available." ;;
        2)  printfc "$NORD_YELLOW" "Could not check for font updates. Try again later." ;;
        *)  printfc "$NORD_GREEN" "Up to date." ;;
    esac

    printfc "$NORD_BLUE" "\n>Termux Config"
    local behind=""
    [ -s "$git_file" ] && behind=$(head -n1 "$git_file")
    case "$behind" in
        ''|0) printfc "$NORD_GREEN" "Up to date." ;;
        *)    printfc "$NORD_YELLOW" "%s new commit(s). Run 'upc'." "$behind" ;;
    esac

    if [ -s "$repos_file" ]; then
        printfc "$NORD_BLUE" "\n>Cloned Repos"
        local label val
        while IFS='|' read -r label val; do
            case "$val" in
                0)        printfc "$NORD_GREEN" "%s: up to date." "$label" ;;
                ''|*[!0-9]*) printfc "$NORD_YELLOW" "%s: could not check (%s)." "$label" "$val" ;;
                *)        printfc "$NORD_YELLOW" "%s: %s commit(s) behind. Run 'uprep'." "$label" "$val" ;;
            esac
        done < "$repos_file"
    fi

    rm -rf "$check_dir"
    echo ""
}

upp() {
    if ! pkg update -y -o Dpkg::Use-Pty=0 > /dev/null 2>&1; then
        printfc "$NORD_RED" "Could not refresh the package list. Showing saved results."
    fi
    local pending=$(_upgradable_pkgs)
    if [ -n "$pending" ]; then
        _print_upgradable "$pending"
        echo ""
    fi

    # 'pkg upgrade' would run 'apt update' again internally (pkg is a wrapper:
    # select_mirror + apt update + apt full-upgrade). The index is already
    # fresh from the refresh above, so jump straight to the upgrade transaction.
    if apt full-upgrade -y; then
        printfc "$NORD_GREEN" "Upgrade complete."
    else
        printfc "$NORD_RED" "Upgrade failed."
    fi
    echo ""
}

upall() {
    printfc "$NORD_BLUE" "\n>Upgrading Packages"
    upp
    upfont
    printfc "$NORD_BLUE" "\n>Syncing Repos"
    uprep
    printfc "$NORD_BLUE" "\n>Syncing Config"
    upc
}

upc() {
    local before after
    before=$(git -C "$TERMUX_CONFIG_PATH" rev-parse HEAD)
    if git -C "$TERMUX_CONFIG_PATH" pull --rebase --autostash; then
        after=$(git -C "$TERMUX_CONFIG_PATH" rev-parse HEAD)
        if [ "$before" != "$after" ]; then
            printfc "$NORD_YELLOW" "Run 'reload' to apply updated configuration."
        fi
    else
        printfc "$NORD_RED" "Config sync failed."
    fi
    echo ""
}

_git_behind_status() {
    local repo_path="$1" label="$2" behind err
    if ! err=$(git -C "$repo_path" fetch --quiet 2>&1); then
        printf '%s|fetchfail: %s\n' "$label" "$(printf '%s' "$err" | tail -n1)"
        return 0
    fi
    if ! behind=$(git -C "$repo_path" rev-list --count 'HEAD..@{u}' 2>/dev/null); then
        printf '%s|noupstream\n' "$label"
        return 0
    fi
    printf '%s|%s\n' "$label" "$behind"
}

uprep() {
    printfc "$NORD_BLUE" "\n>Repo Sync"
    local entry repo_url repo_dest repo_path repo_name status label behind
    local found=false updated=0
    for entry in "${CLONE_REPOS[@]}"; do
        IFS='|' read -r repo_url repo_dest <<< "$entry"
        repo_path="${repo_dest/#\~/$HOME}"
        repo_name="${repo_url##*/}"
        repo_name="${repo_name%.git}"
        repo_path="$repo_path/$repo_name"
        [ -d "$repo_path/.git" ] || continue
        found=true
        status=$(_git_behind_status "$repo_path" "$repo_name")
        IFS='|' read -r label behind <<< "$status"
        if [[ "$behind" =~ ^[0-9]+$ ]]; then
            (( behind == 0 )) && continue
            printfc "$NORD_YELLOW" "Pulling %s..." "$repo_name"
            if git -C "$repo_path" pull --rebase --autostash; then
                printfc "$NORD_GREEN" "Updated %s" "$repo_name"
                ((updated++))
            else
                printfc "$NORD_RED" "Failed to update %s." "$repo_name"
            fi
        else
            printfc "$NORD_RED" "Could not check %s (%s)." "$repo_name" "$behind"
        fi
    done
    if [[ "$found" == false ]]; then
        printfc "$NORD_YELLOW" "No cloned repos found — run setup.sh to clone them."
    elif (( updated == 0 )); then
        printfc "$NORD_GREEN" "All repos up to date"
    else
        printfc "$NORD_YELLOW" "%d repo(s) updated" "$updated"
    fi
    echo ""
}

upfont() {
    source "$TERMUX_CONFIG_PATH/helpers/font.sh"

    printfc "$NORD_BLUE" "\n>Updating Nerd Font"
    local rc=0
    _font_setup || rc=$?
    case "$rc" in
        0)
            printfc "$NORD_GREEN" "Font updated."
            ;;
        1)
            printfc "$NORD_GREEN" "Font already up to date."
            ;;
        2)
            printfc "$NORD_RED" "Download failed. Check internet."
            return 1
            ;;
        3)
            printfc "$NORD_RED" "Font asset not found."
            return 1
            ;;
    esac
    echo ""
}

inst() {
    local selected=$(apt-cache pkgnames 2>/dev/null | sort | fzf \
        -m \
        --header='(TAB: Select, Enter: Install)' \
        --prompt="Install > " \
        --preview='apt-cache show {1} 2>/dev/null' \
        --preview-window=down:10:hidden:wrap \
        --bind 'ctrl-p:toggle-preview' | tr '\n' ' ' | sed 's/ $//')

    [[ -z "$selected" ]] && return 0

    printfc "$NORD_YELLOW" "\nSelected to install:"
    echo "$selected" | sed 's/ /\n/g; s/^/+ /'
    echo ""

    history -s "pkg install -y $selected"
    pkg install -y $selected
}

uinst() {
    local selected=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 2>/dev/null | awk '$1 ~ /^ii/ {print $2}' | fzf \
        -m \
        --header='(TAB: Select, Enter: Uninstall)' \
        --prompt="Uninstall > " \
        --preview='apt-cache show {1} 2>/dev/null' \
        --preview-window=down:10:hidden:wrap \
        --bind 'ctrl-p:toggle-preview' | tr '\n' ' ' | sed 's/ $//')

    [[ -z "$selected" ]] && return 0

    printfc "$NORD_YELLOW" "\nSelected for removal:"
    echo "$selected" | sed 's/ /\n/g; s/^/- /'
    echo ""

    history -s "pkg uninstall -y $selected"
    pkg uninstall -y $selected
}

cleanup() {
    printfc "$NORD_BLUE" "\n>Package Cleanup"
    pkg clean
    apt autoremove -y
    if [ -d "$HOME/.trash" ] && [ -n "$(ls -A "$HOME/.trash" 2>/dev/null)" ]; then
        local trash_size=$(du -sh "$HOME/.trash" 2>/dev/null | awk '{print $1}')
        yes | trash-empty --trash-dir "$HOME/.trash" 0
        printfc "$NORD_BLUE" "\n>Trash"
        printfc "$NORD_GREEN" "Trash emptied."
    fi
    echo ""
}

sz() {
    if [ -z "$1" ]; then
        printfc "$NORD_YELLOW" "Usage: sz <file/folder>"
        return 1
    fi
    if [ ! -e "$1" ]; then
        printfc "$NORD_RED" "Path not found: %s" "$1"
        return 1
    fi
    local size=$(du -sh "$1" | awk '{print $1}')
    printfc "$NORD_SNOW_1" "%s → %s" "$1" "$size"
}

trash() {
    local targets=()
    for arg in "$@"; do
        if [[ -e "$arg" || -L "$arg" ]]; then
            targets+=("$arg")
        else
            echo "Error: Path not found: $arg"
        fi
    done

    [[ ${#targets[@]} -eq 0 ]] && return 1
    command mkdir -p "$HOME/.trash"
    for item in "${targets[@]}"; do
        trash-put --trash-dir "$HOME/.trash" "$item"
    done
}

# --- Trash management (layout: ~/.trash/files/<name>, ~/.trash/info/<name>.trashinfo) ---

# Decodes the percent-encoded Path= value from a .trashinfo file.
# trash-put writes Path= relative to the volume root (here /data), without the
# leading "/". Resolve it against that mount point; otherwise restores would
# land relative to the current directory.
_trash_decode() {
    local p top
    p=$(printf '%b' "${1//%/\\x}")
    if [[ "$p" != /* ]]; then
        top=$(stat -c %m "$HOME" 2>/dev/null) || top=""
        p="${top%/}/$p"
    fi
    printf '%s' "$p"
}

# Prints one "name<TAB>date<TAB>original path" line per trash entry, newest first.
_trash_entries() {
    local info name path date line
    for info in "$HOME/.trash/info"/*.trashinfo; do
        [ -e "$info" ] || continue
        name="${info##*/}"
        name="${name%.trashinfo}"
        [ -e "$HOME/.trash/files/$name" ] || [ -L "$HOME/.trash/files/$name" ] || continue
        path=""
        date=""
        while IFS= read -r line; do
            case "$line" in
                Path=*)         path="${line#Path=}" ;;
                DeletionDate=*) date="${line#DeletionDate=}" ;;
            esac
        done < "$info"
        date="${date/T/ }"
        printf '%s\t%s\t%s\n' "$name" "$date" "$(_trash_decode "$path")"
    done | sort -t$'\t' -k2,2r
}

# fzf multi-select over trash entries. Shows names only; Ctrl-P toggles a detail
# pane. The preview reads the entry's fields via fzf's {1}/{2}/{3} placeholders
# (tab-delimited: name, date, original path). Prints the selected full lines.
_trash_pick() {
    local preview='printf "Name:      %s\nOriginal:  %s\nDeleted:   %s\n" {1} {3} {2}
item="$HOME/.trash/files/"{1}
if [ -L "$item" ]; then k=symlink; elif [ -d "$item" ]; then k=directory; else k=file; fi
printf "Type:      %s\nSize:      %s\nTrash:     %s\n" "$k" "$(du -sh -- "$item" 2>/dev/null | cut -f1)" "$item"'
    _trash_entries | fzf -m \
        --delimiter=$'\t' \
        --with-nth=1 \
        --bind 'ctrl-a:select-all' \
        --bind 'ctrl-p:toggle-preview' \
        --preview "$preview" \
        --preview-window=hidden:up:wrap \
        --header="$1" \
        --prompt="$2"
}

# Asks a [Y/n] question. Enter defaults to yes; y/yes is yes, anything else is no.
_trash_confirm() {
    local reply
    printfc -n "$NORD_RED" "%s [Y/n] " "$1"
    read -r reply
    [[ -z "$reply" || "$reply" =~ ^[yY]([eE][sS])?$ ]]
}

trashls() {
    local entries name date path
    entries=$(_trash_entries)
    if [ -z "$entries" ]; then
        printfc "$NORD_GREEN" "Trash is empty."
        return 0
    fi

    printfc "$NORD_BLUE" "\n>Trash"
    while IFS=$'\t' read -r name date path; do
        printfc -n "$NORD_SNOW_1" "%s  " "$path"
        printfc "$NORD_YELLOW" "%s" "$date"
    done <<< "$entries"
    printfc "$NORD_YELLOW" "\n%s item(s)." "$(grep -c . <<< "$entries")"
    echo ""
}

trashclean() {
    local entries count name date path
    entries=$(_trash_entries)
    count=$(ls -A "$HOME/.trash/files" 2>/dev/null | grep -c .)
    if [ "$count" -eq 0 ]; then
        printfc "$NORD_GREEN" "Trash is empty."
        return 0
    fi

    printfc "$NORD_YELLOW" "\nAbout to permanently delete:"
    if [ -n "$entries" ]; then
        while IFS=$'\t' read -r name date path; do
            printfc "$NORD_SNOW_1" "  - %s" "$path"
        done <<< "$entries"
    fi
    echo ""

    if ! _trash_confirm "Permanently delete all $count item(s) in trash? This cannot be undone."; then
        printfc "$NORD_SNOW_1" "Cancelled."
        return 0
    fi

    yes | trash-empty --trash-dir "$HOME/.trash" 0
    printfc "$NORD_GREEN" "Trash emptied."
}

trashdel() {
    if [ -z "$(_trash_entries)" ]; then
        printfc "$NORD_GREEN" "Trash is empty."
        return 0
    fi

    local selected
    selected=$(_trash_pick "(TAB: Select, Ctrl-A: All, Ctrl-P: Details)" "Delete > ")
    [[ -z "$selected" ]] && return 0

    local count name date path
    count=$(grep -c . <<< "$selected")

    printfc "$NORD_YELLOW" "\nSelected for permanent deletion:"
    while IFS=$'\t' read -r name date path; do
        printfc "$NORD_SNOW_1" "  - %s" "$path"
    done <<< "$selected"
    echo ""

    if ! _trash_confirm "Permanently delete $count item(s)? This cannot be undone."; then
        printfc "$NORD_SNOW_1" "Cancelled."
        return 0
    fi

    while IFS=$'\t' read -r name date path; do
        rm -rf -- "$HOME/.trash/files/$name" "$HOME/.trash/info/$name.trashinfo"
    done <<< "$selected"
    printfc "$NORD_GREEN" "Deleted %s item(s)." "$count"
}

trashres() {
    if [ -z "$(_trash_entries)" ]; then
        printfc "$NORD_GREEN" "Trash is empty."
        return 0
    fi

    local selected
    selected=$(_trash_pick "(TAB: Select, Ctrl-A: All, Ctrl-P: Details)" "Restore > ")
    [[ -z "$selected" ]] && return 0

    local count name date path src dest
    count=$(grep -c . <<< "$selected")

    printfc "$NORD_YELLOW" "\nSelected for restore:"
    while IFS=$'\t' read -r name date path; do
        printfc "$NORD_SNOW_1" "  - %s" "$path"
    done <<< "$selected"
    echo ""

    if ! _trash_confirm "Restore $count item(s) to their original location?"; then
        printfc "$NORD_SNOW_1" "Cancelled."
        return 0
    fi

    while IFS=$'\t' read -r name date path; do
        src="$HOME/.trash/files/$name"
        dest="$path"

        # Never overwrite a file that now exists at the original location.
        if [ -e "$dest" ] || [ -L "$dest" ]; then
            printfc "$NORD_RED" "Already exists, skipped: %s" "$dest"
            continue
        fi
        if ! command mkdir -p -- "$(dirname -- "$dest")"; then
            printfc "$NORD_RED" "Cannot create parent directory for: %s" "$dest"
            continue
        fi
        if mv -- "$src" "$dest"; then
            rm -f -- "$HOME/.trash/info/$name.trashinfo"
            printfc "$NORD_GREEN" "Restored: %s" "$dest"
        else
            printfc "$NORD_RED" "Failed to restore: %s" "$dest"
        fi
    done <<< "$selected"
}

cleanimg() {
    if [ $# -eq 0 ]; then
        printfc "$NORD_YELLOW" "Usage: cleanimg <image>..."
        return 1
    fi

    local img path err base ext dir newpath failed=0
    for img in "$@"; do
        # A full path is passed rather than '$img' (via realpath) so leading-dash
        # filenames can't be parsed as exiftool options. Note this can't use '--'
        # — to exiftool that means "exclude tag". -q keeps exiftool silent on
        # success; the exit code decides the result and $err carries its error
        # text on failure.
        path=$(realpath -- "$img" 2>/dev/null)
        if [ -z "$path" ]; then
            printfc "$NORD_RED" "Not found: %s" "$img"
            failed=1
            continue
        fi
        if ! err=$(exiftool -q -all= -overwrite_original "$path" 2>&1); then
            printfc "$NORD_RED" "Failed to clean: %s" "$img"
            [ -n "$err" ] && echo "$err" | sed 's/^/  /'
            failed=1
            continue
        fi
        printfc "$NORD_GREEN" "Cleaned metadata: %s" "$img"

        # Rename to a random alphanumeric name, keeping the extension. Retry on
        # collision so an existing file is never overwritten.
        base=$(basename -- "$path")
        ext=""
        [[ "$base" == *.* ]] && ext=".${base##*.}"
        dir=$(dirname -- "$path")
        while :; do
            newpath="$dir/$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 12)$ext"
            [ -e "$newpath" ] || break
        done
        if mv -- "$path" "$newpath"; then
            printfc "$NORD_GREEN" "Renamed: %s → %s" "$img" "$(basename -- "$newpath")"
        else
            printfc "$NORD_RED" "Failed to rename: %s" "$img"
            failed=1
        fi
    done
    return $failed
}

# --- Navigation & Utilities ---

alias ls='ls --color=auto -F'
alias lsl='ls -lh'
alias lsa='ls -a'
alias lsla='ls -lah'
alias rmr='rm -r'
alias rmrf='rm -rf'
alias cpr='cp -r'
alias cpa='cp -a'
alias ..='cd ..'
alias ...='cd ../..'
alias sd='cd ~/storage/shared'
alias reload='source ~/.bashrc && printfc "$NORD_GREEN" "Shell reloaded."'
alias clear='clear && sys'

ff() {
    if [ -z "$1" ]; then
        printfc "$NORD_YELLOW" "Usage: ff <path>"
        return 1
    fi

    local search_path="$1"

    if [ ! -e "$search_path" ]; then
        printfc "$NORD_RED" "Path not found: %s" "$search_path"
        return 1
    fi

    local selection
    selection=$(fd --hidden --color never . "$search_path" 2>/dev/null | fzf --no-multi --layout=reverse --height=40% --header="Searching: $search_path")

    if [ -n "$selection" ]; then
        local escaped="\"${selection}\""
        printfc "$NORD_YELLOW" "Selected: %s" "$escaped"

        if command -v termux-clipboard-set >/dev/null 2>&1; then
            echo -n "$escaped" | termux-clipboard-set
            printfc "$NORD_GREEN" "Copied to clipboard."
        fi
    fi
}

_fhist() {
    local selections=$(history | awk '{$1=""; print substr($0,2)}' | tac | awk '!seen[$0]++' | fzf \
        -m \
        --header='(Enter: Run)' \
        --prompt="History > " \
    )

    if [ -n "$selections" ]; then
        local cmd=""
        while IFS= read -r line; do
            if [ -z "$cmd" ]; then
                cmd="$line"
            else
                cmd="$cmd & $line"
            fi
        done <<< "$selections"

        READLINE_LINE="$cmd"
        READLINE_POINT=${#cmd}
    fi
}
bind -x '"\C-h": _fhist'

wa() {
    if [[ -z "$1" ]]; then
        printfc "$NORD_YELLOW" "Usage: wa <phone_number>"
        printfc "$NORD_SNOW_1" "Example: wa 0771234567"
        return 1
    fi

    local number="${1//[^0-9+]/}"

    if [[ -z "$number" ]]; then
        printfc "$NORD_RED" "Invalid number: %s" "$1"
        return 1
    fi

    if [[ "$number" != +* ]]; then
        number="${number#0}"
        [[ "$number" != 94* ]] && number="94${number}"
    fi

    local url="https://wa.me/${number}"
    local display="${number#+}"
    printfc "$NORD_SNOW_1" "Opening WhatsApp chat → +%s" "$display"
    termux-open-url "$url"
}

# --- Initialization ---
sys
