#!/data/data/com.termux/files/usr/bin/bash
# ==============================================================================
# WIREPROXY MANAGER
# ==============================================================================
source "$TERMUX_CONFIG_PATH/helpers/colors-nord.sh"
source "$TERMUX_CONFIG_PATH/helpers/printer.sh"
source "$TERMUX_CONFIG_PATH/helpers/dep-checker.sh"
source "$TERMUX_CONFIG_PATH/helpers/wpm-helper.sh"

if ! _test_dependencies "wireproxy" "sv" "sv-enable" "sv-disable" "cmp" "fzf"; then
    printfc "$NORD_RED" "Missing dependencies: %s" "${_MISSING_DEPS[*]}"
    exit 1
fi

export SVDIR="$PREFIX/var/service"
SERVICE_BASE_DIR="$PREFIX/var/service"
CONFIG_DIR="$HOME/.config/termux-config-files/wpm"

# --- Internal Helpers ---

# Show "???" when the tunnel config is missing.
_tunnel_port() {
    local s_name="$1"
    local base_name="${s_name%-wpm}"
    local conf_file="$CONFIG_DIR/${base_name}.conf"
    [ -f "$conf_file" ] || { printf '%s\n' "???"; return 0; }
    grep "BindAddress" "$conf_file" | cut -d':' -f2
}

# Shared fzf picker used across start, stop, restart, and remove actions
_select_tunnels_fzf() {
    local prompt_msg="$1"
    local -a services=("$SERVICE_BASE_DIR"/*-wpm)

    [[ -d "${services[0]}" ]] || {
        printfc "$NORD_YELLOW" "No tunnels found."
        echo ""
        return 1
    }

    local menu_items=""
    for s in "${services[@]}"; do
        [[ -d "$s" ]] || continue
        local s_name=$(basename "$s")
        local state=$(sv status "$s_name" 2>/dev/null | awk '{sub(/:$/,"",$1); print $1}')

        local base_name="${s_name%-wpm}"
        local port=$(_tunnel_port "$s_name")

        menu_items+="$(printf "%-18s | %-4s | :%s\n" "$base_name" "[$state]" "$port")\n"
    done

    local selections
    selections=$(echo -e "$menu_items" | sed '/^\s*$/d' | fzf -m \
        --header="TAB to select, CTRL-A to toggle all, ENTER to confirm" \
        --prompt="$prompt_msg" \
        --bind="ctrl-a:toggle-all" \
        --color="16,header:4,prompt:6,pointer:2,hl:2")

    if [[ -z "$selections" ]]; then
        printfc "$NORD_YELLOW" "Cancelled."
        echo ""
        return 1
    fi

    local mapped_selections=""
    while read -r line; do
        [[ -z "$line" ]] && continue
        local selected_base=$(echo "$line" | awk '{print $1}')
        mapped_selections+="${selected_base}-wpm\n"
    done <<< "$selections"

    echo -e "$mapped_selections" | sed '/^\s*$/d'
}

# --- Actions ---

list_proxies() {
    local -a services=("$SERVICE_BASE_DIR"/*-wpm)
    [[ -d "${services[0]}" ]] || {
        printfc "$NORD_YELLOW" "No active tunnels."
        echo ""
        return 0
    }

    printfc "$NORD_SNOW_1" "\n%-25s %-10s %-8s" "SERVICE" "STATUS" "PORT"
    printfc "$NORD_POLAR_4" "─────────────────────────────────────────────"

    local s s_name state port row_color
    for s in "${services[@]}"; do
        [[ -d "$s" ]] || continue
        s_name=$(basename "$s")
        state=$(sv status "$s_name" 2>/dev/null | awk '{sub(/:$/,"",$1); print $1}')
        port=$(_tunnel_port "$s_name")
        row_color="$NORD_RED"
        [[ "$state" == "run" ]] && row_color="$NORD_GREEN"
        printfc "$row_color" "%-25s %-10s %-8s" "$s_name" "$state" "$port"
    done

    echo ""
}

add_proxy() {
    if [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ]; then
        printfc "$NORD_YELLOW" "Usage: wpm add <name> <config> <port>"
        return 1
    fi

    local custom_name="$1"
    local wg_path="$2"
    local proxy_port="$3"

    if [[ ! $custom_name =~ ^[[:alnum:]_][[:alnum:]_.-]*$ ||
          ! $proxy_port =~ ^[1-9][0-9]{0,4}$ ]] || (( proxy_port > 65535 )); then
        printfc "$NORD_RED" "Invalid tunnel name or port."
        return 1
    fi

    local service_name="${custom_name}-wpm"
    local FINAL_CONFIG="$CONFIG_DIR/${custom_name}.conf"
    local SERVICE_DIR="$SERVICE_BASE_DIR/$service_name"

    # Check for duplicate name
    if [[ -L $CONFIG_DIR || -e $SERVICE_DIR || -L $SERVICE_DIR || -e $FINAL_CONFIG || -L $FINAL_CONFIG ]]; then
        printfc "$NORD_RED" "A tunnel or config with the name '%s' already exists." "$custom_name"
        return 1
    fi

    # Validate source configuration file
    if [ ! -f "$wg_path" ]; then
        printfc "$NORD_RED" "Config not found: %s" "$wg_path"
        return 1
    fi

    local conf existing_port embedded=0
    if grep -q '^\[Socks5\]' "$wg_path"; then
        embedded=1
        existing_port=$(grep "BindAddress" "$wg_path" | cut -d':' -f2)
        if [[ $existing_port != "$proxy_port" ]]; then
            printfc "$NORD_RED" "Embedded Socks5 port must match %s." "$proxy_port"
            return 1
        fi
    fi
    for conf in "$CONFIG_DIR"/*.conf; do
        [[ -f $conf ]] || continue
        if grep "BindAddress" "$conf" | cut -d':' -f2 | grep -Fxq "$proxy_port"; then
            printfc "$NORD_RED" "Port %s is already in use by %s" "$proxy_port" "${conf##*/}"
            return 1
        fi
    done

    umask 077
    mkdir -p "$CONFIG_DIR" || return 1
    if ! (
        set -C
        {
            if (( ! embedded )); then
                printf '[Socks5]\nBindAddress = 127.0.0.1:%s\n\n' "$proxy_port" || exit 1
            fi
            cat -- "$wg_path"
        } > "$FINAL_CONFIG"
    ); then
        printfc "$NORD_RED" "Could not create %s." "$FINAL_CONFIG"
        return 1
    fi
    mkdir "$SERVICE_DIR" && _wpm_runner "$FINAL_CONFIG" > "$SERVICE_DIR/run" &&
        chmod +x "$SERVICE_DIR/run" || {
            printfc "$NORD_RED" "Could not install service. Config kept at %s." "$FINAL_CONFIG"
            return 1
        }

    local waited=0
    until [ -p "$SERVICE_DIR/supervise/ok" ] || [ "$waited" -ge 50 ]; do
        sleep 0.1
        ((waited++))
    done

    local enabled=0
    for attempt in 1 2 3; do
        if sv-enable "$service_name" > /dev/null 2>&1; then
            enabled=1
            break
        fi
        sleep 0.3
    done

    if [ "$enabled" -eq 1 ]; then
        printfc "$NORD_GREEN" "Tunnel enabled: %s" "$service_name"
    else
        printfc "$NORD_RED" "Failed to enable tunnel."
        return 1
    fi
    echo ""
}

_tunnel_action() {
    local verb="$1" gerund="$2" past="$3" failed=0
    local selections
    selections=$(_select_tunnels_fzf "Select tunnel(s) to $verb: ") || return 0

    echo ""
    while read -r line; do
        [[ -z "$line" ]] && continue
        local s_name=$(echo "$line" | awk '{print $1}')
        printfc "$NORD_SNOW_1" "$gerund: %s" "$s_name"
        if sv "$verb" "$s_name"; then
            printfc "$NORD_GREEN" "$past: %s" "$s_name"
        else
            printfc "$NORD_RED" "Failed to $verb: %s" "$s_name"
            failed=1
        fi
    done <<< "$selections"
    return "$failed"
}

remove_proxy() {
    local selections s_name failed=0
    selections=$(_select_tunnels_fzf "Select tunnel(s) to remove: ") || return 0
    while IFS= read -r s_name; do
        [[ -n $s_name ]] || continue
        if _remove_wpm_tunnel "$s_name" "$CONFIG_DIR" "$SERVICE_BASE_DIR"; then
            printfc "$NORD_GREEN" "Removed %s. Backup: %s" "$s_name" "$_WPM_BACKUP"
        else
            printfc "$NORD_RED" "Could not remove %s. Check service and backups." "$s_name"
            failed=1
        fi
    done <<< "$selections"
    return "$failed"
}

refresh_proxies() {
    local -a services=("$SERVICE_BASE_DIR"/*-wpm)
    [[ -d "${services[0]}" ]] || {
        printfc "$NORD_YELLOW" "No tunnels to restart."
        echo ""
        return 0
    }

    local failed=0
    for s in "${services[@]}"; do
        [[ -d "$s" ]] || continue
        local s_name=$(basename "$s")
        printfc "$NORD_SNOW_1" "Restarting: %s" "$s_name"
        sv restart "$s_name" || ((failed++))
    done

    echo ""
    if [ "$failed" -eq 0 ]; then
        printfc "$NORD_GREEN" "All tunnels restarted."
    else
        printfc "$NORD_RED" "Failed to restart %s tunnel(s)." "$failed"
        return 1
    fi
    echo ""
}

# --- Router ---
case "$1" in
    add)     add_proxy "$2" "$3" "$4" ;;
    rm)      remove_proxy ;;
    start)   _tunnel_action "start" "Starting" "Started" ;;
    stop)    _tunnel_action "stop" "Stopping" "Stopped" ;;
    restart) _tunnel_action "restart" "Restarting" "Restarted" ;;
    ls)      list_proxies ;;
    refresh) refresh_proxies ;;
    *)
        printfc "$NORD_SNOW_1" "add <name> <conf> <port>     Add a proxy"
        printfc "$NORD_SNOW_1" "rm                           Remove a proxy"
        printfc "$NORD_SNOW_1" "start                        Start target proxy service(s)"
        printfc "$NORD_SNOW_1" "stop                         Stop target proxy service(s)"
        printfc "$NORD_SNOW_1" "restart                      Restart target proxy service(s)"
        printfc "$NORD_SNOW_1" "ls                           List proxies"
        printfc "$NORD_SNOW_1" "refresh                      Restart All Proxy Services"
        echo ""
        exit 1
        ;;
esac
