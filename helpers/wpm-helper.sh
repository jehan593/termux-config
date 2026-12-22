# ==============================================================================
# wpm-helper.sh — shared by tools/wpm.sh and reset.sh
# ==============================================================================

# Backs up a tunnel's config and tears down its service.
# Returns 1 if sv-disable failed (caller decides how to report it); the
# returns 2 before teardown if the backup cannot be saved.
_remove_wpm_tunnel() {
    local s_name="$1" conf_dir="$2" service_base_dir="$3"
    local base_name="${s_name%-wpm}"
    local conf_file="$conf_dir/${base_name}.conf"
    local disabled=0

    if [ -f "$conf_file" ]; then
        local backup_dir="$HOME/wpm-backups" tmp
        mkdir -p "$backup_dir" || return 2
        tmp=$(mktemp "$backup_dir/.wpm.XXXXXXXX") || return 2
        if ! cp "$conf_file" "$tmp" || ! mv -fT "$tmp" "$backup_dir/$base_name.conf"; then
            rm -f "$tmp"
            return 2
        fi
    fi

    sv-disable "$s_name" > /dev/null 2>&1 || disabled=1
    rm -rf "$service_base_dir/$s_name"
    rm -f "$conf_file"

    return "$disabled"
}
