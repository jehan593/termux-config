# ==============================================================================
# TERMINAL CONFIGURATION (Nord Aesthetic)
# ==============================================================================
source "$TERMUX_CONFIG_PATH/helpers/colors-nord.sh"
source "$TERMUX_CONFIG_PATH/helpers/printer.sh"
source "$TERMUX_CONFIG_PATH/helpers/dep-checker.sh"
source "$TERMUX_CONFIG_PATH/helpers/repo-list.sh"

_require_commands() {
    _test_dependencies "$@" && return 0
    printfc "$NORD_RED" "Missing commands: %s. Run setup.sh." "${_MISSING_DEPS[*]}" >&2
    return 1
}

# --- History Settings ---
HISTSIZE=10000
HISTFILESIZE=20000
HISTCONTROL=ignoredups:erasedups
shopt -s histappend

# --- Default Editor ---
command -v nvim >/dev/null && export EDITOR=nvim

# Shared runtime cache (sys battery data, starship init script, ...)
_SYS_CACHE_DIR="$HOME/.cache/termux-config"
_SYS_CACHE="$_SYS_CACHE_DIR/sys"
_SYS_TTL=60

# --- Shell Prompt ---

# Key the full init by binary identity and change time. Other sessions only
# see complete cache files, even during an upgrade.
_init_starship_cached() {
    local bin stamp cache="$_SYS_CACHE_DIR/starship.bash" header init tmp
    bin=$(type -P starship) || return 1
    stamp=$(stat -Lc '%d:%i:%Z:%s' "$bin") || return 1
    if [[ -s $cache && -O $cache && ! -L $cache ]] &&
       IFS= read -r header < "$cache" && [[ $header == "# $stamp" ]]; then
        source "$cache" && return 0
    fi
    init=$("$bin" init bash --print-full-init) && [[ -n $init ]] || return 1
    if mkdir -p "$_SYS_CACHE_DIR" && tmp=$(mktemp "$cache.XXXXXXXX"); then
        printf '# %s\n%s\n' "$stamp" "$init" > "$tmp" && mv -fT "$tmp" "$cache" || rm -f "$tmp"
    fi
    eval "$init"
}
_init_starship_cached || PS1='\u@\h:\w\$ '
if command -v zoxide >/dev/null; then eval "$(zoxide init bash)"; fi

# --- System Functions ---

# Cache only the battery. Query the live IP separately because concurrent
# Termux:API calls interfere with each other.
_sys_refresh() {
    mkdir -p "$_SYS_CACHE_DIR"
    # File redirects, NOT pipes: `timeout` kills the CLI after N seconds, but
    # a lingering termux-am child can hold a pipe open and stall command
    # substitution for tens of seconds. With a file redirect the command
    # returns as soon as `timeout` fires. The two calls stay sequential —
    # concurrent termux-api calls clobber each other's result.
    local batt_file="$_SYS_CACHE_DIR/.batt.$BASHPID"
    timeout 4 termux-battery-status 2>/dev/null > "$batt_file"

    local batt_pct batt_state
    read -r batt_pct batt_state < <(awk -F'[:,]' '
        /"percentage"/ { gsub(/ /,"",$2); pct=$2 }
        /"status"/     { gsub(/[" ]/,"",$2); state=$2 }
        END { if (pct ~ /^[0-9]+$/) print pct, state }
    ' "$batt_file")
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
    local ip_file="$_SYS_CACHE_DIR/.ip.$BASHPID"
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

source "$TERMUX_CONFIG_PATH/helpers/updates.sh"

inst() {
    _require_commands fzf apt-cache || return 1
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
    _require_commands fzf dpkg-query || return 1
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
        _require_commands trash-empty || return 1
        yes | trash-empty --trash-dir "$HOME/.trash" 0 || return 1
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
    _require_commands trash-put || return 1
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
    _require_commands trash-empty || return 1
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

    yes | trash-empty --trash-dir "$HOME/.trash" 0 || return 1
    printfc "$NORD_GREEN" "Trash emptied."
}

trashdel() {
    _require_commands fzf || return 1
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
    _require_commands fzf || return 1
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
    _require_commands exiftool || return 1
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
    _require_commands fd fzf || return 1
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
    _require_commands fzf || return 1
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
[[ $- == *i* ]] && bind -x '"\C-h": _fhist'

wa() {
    _require_commands termux-open-url || return 1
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
if [[ $- == *i* ]]; then sys; fi
