# Rewrite only our exact job. A failed read must never turn into an empty
# replacement crontab. Cronie reports a missing table with status 1.
_yearwall_schedule() (
    local action=$1 job="0 0 * * * $2" dir rc=0 line
    dir=$(mktemp -d) || return 1
    trap 'rm -rf -- "$dir"' EXIT
    LC_ALL=C crontab -l > "$dir/old" 2> "$dir/error" || rc=$?
    if (( rc )); then
        [[ $rc == 1 && ! -s $dir/old && $(<"$dir/error") == "no crontab for $(id -un)" ]] || return 1
    fi
    if [[ $action == status ]]; then
        grep -Fxq -- "$job" "$dir/old"
        return
    fi
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line != "$job" ]]; then printf '%s\n' "$line" || return 1; fi
    done < "$dir/old" > "$dir/new" || return 1
    if [[ $action == setup ]]; then printf '%s\n' "$job" >> "$dir/new" || return 1; fi
    if cmp -s "$dir/old" "$dir/new"; then return 0; else rc=$?; fi
    (( rc == 1 )) || return 1
    crontab - < "$dir/new"
)

_remove_yearwall_setup() {
    local yearwall_dir=$1 boot_script=$2 default_wallpaper=$3 profile_script=$4
    _yearwall_schedule remove "$yearwall_dir/yearwall_update.sh" || return 1
    termux-wallpaper -f "$default_wallpaper" -l || return 1
    rm -f "$boot_script" "$profile_script" "$yearwall_dir/yearwall_generated.png" &&
        rm -f "$yearwall_dir/yearwall_update.sh"
}
