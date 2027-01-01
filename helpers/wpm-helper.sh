# Only change the SOCKS binding in the private copy. Preserve the requested
# port check and reject ambiguous sections before creating a service.
_wpm_config() {
    LC_ALL=C awk -v port="$2" '
        { sub(/\r$/, ""); line = tolower($0) }
        line ~ /^[ \t]*\[/ {
            socks = (line ~ /^[ \t]*\[socks5\]/)
            if (socks && ++sections > 1) exit 1
        }
        socks && line ~ /^[ \t]*bindaddress[ \t]*=/ {
            if (++bindings > 1 || line !~ (":" port "[ \t]*$")) exit 1
            print "BindAddress = 127.0.0.1:" port
            next
        }
        { print }
        END {
            if (!NR || (sections && !bindings)) exit 1
            if (!sections) print "\n[Socks5]\nBindAddress = 127.0.0.1:" port
        }
    ' < "$1"
}

# Only operate on service directories containing our exact generated runner.
_wpm_runner() {
    printf '#!/data/data/com.termux/files/usr/bin/sh\nexec wireproxy -s -c "%s" 2>&1\n' "$1"
}

_wpm_managed() {
    local service=$1 config=$2 extra
    [[ -d $service && ! -L $service && -f $service/run && ! -L $service/run &&
       ! -L $service/down && ! -L $service/supervise ]] || return 1
    extra=$(find "$service" -mindepth 1 -maxdepth 1 ! -name run ! -name down ! -name supervise -print -quit) || return 1
    [[ -z $extra ]] && _wpm_runner "$config" | cmp -s - "$service/run"
}

_wpm_backup() (
    local config=$1 root="$HOME/wpm-backups" dir file
    umask 077
    [[ ! -L $root && ! -L $config && -s $config && -f $config ]] || return 1
    mkdir -p "$root" || return 1
    dir=$(mktemp -d "$root/$(date +%Y%m%d-%H%M%S).XXXXXXXX") || return 1
    file="$dir/${config##*/}"
    if ! cp -- "$config" "$file" || ! chmod 600 "$file" || ! cmp -s "$config" "$file"; then
        rm -f -- "$file"
        rmdir "$dir"
        return 1
    fi
    printf '%s\n' "$file"
)

# Return 2 for backup failures. Always leave the config in place when
# stopping the service or verifying its identity fails.
_remove_wpm_tunnel() {
    local status name=$1 conf_dir=$2 service="$3/$1" config="$2/${1%-wpm}.conf"
    _WPM_BACKUP=""
    [[ $name =~ ^[[:alnum:]_][[:alnum:]_.-]*-wpm$ && ! -L $conf_dir ]] || return 1
    _wpm_managed "$service" "$config" || return 1
    _WPM_BACKUP=$(_wpm_backup "$config") || return 2
    sv-disable "$name" >/dev/null 2>&1 || return 1
    status=$(sv status "$name") && [[ $status == "down: $name:"* && -f $service/down ]] || return 1
    _wpm_managed "$service" "$config" && cmp -s "$config" "$_WPM_BACKUP" || return 1
    rm -rf -- "$service" && rm -- "$config"
}
