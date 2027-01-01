# --- Upgradable Package List (shared by cup and upp) ---

# Echoes one line per upgradable package in apt's format:
#   name/repo newversion arch [upgradable from: oldversion]
# Run 'pkg update' first for fresh data.
_upgradable_pkgs() {
    local listing
    listing=$(LC_ALL=C apt list --upgradable 2>/dev/null) || return 1
    awk '/\[upgradable/ { print }' <<< "$listing"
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
        local old_ver="${line##*from: }"
        old_ver=${old_ver%]}
        printfc -n "$NORD_YELLOW" "%s  " "$pkg"
        printfc "$NORD_SNOW_1" "[%s → %s]" "$old_ver" "$new_ver"
    done

    local count=$(printf '%s\n' "$upgradable" | grep -c '\[upgradable')
    printfc "$NORD_YELLOW" "\n%s update(s) available." "$count"
}

_package_updates() {
    local pending
    if ! pkg update -y -o Dpkg::Use-Pty=0 -o APT::Update::Error-Mode=any >/dev/null 2>&1; then
        printfc "$NORD_RED" "Could not refresh the package list."
        return 1
    fi
    if ! pending=$(_upgradable_pkgs); then
        printfc "$NORD_RED" "Could not list package updates."
        return 1
    fi
    _print_upgradable "$pending"
}

# Git can exit successfully even when reapplying an autostash left conflicts.
_git_check_index() {
    local path=$1 unmerged
    if [[ ! -d $path/.git && ! -f $path/.git ]]; then
        echo "missing checkout"
    elif ! unmerged=$(git -C "$path" ls-files --unmerged 2>/dev/null); then
        echo "could not check Git index"
    elif [[ -n $unmerged ]]; then
        echo "unresolved conflicts, check git status and git stash list"
    else
        return 0
    fi
    return 1
}

_git_behind_status() {
    local path=$1 expected=$2 behind branch
    _git_check_index "$path" || return 1
    if [[ -n $expected ]]; then
        if ! _repo_matches "$path" "$expected" ||
           ! branch=$(git -C "$path" branch --show-current) || [[ -z $branch ]] ||
           [[ $(git -C "$path" config --get "branch.$branch.remote") != origin ]]; then
            echo "unexpected checkout or upstream"
            return 1
        fi
    fi
    if ! GIT_TERMINAL_PROMPT=0 timeout -k 2 15 git -C "$path" fetch --quiet </dev/null 2>/dev/null; then
        echo "fetch failed or timed out"
    elif ! behind=$(git -C "$path" rev-list --count 'HEAD..@{u}' 2>/dev/null) ||
         [[ ! $behind =~ ^[0-9]+$ ]]; then
        echo "upstream check failed"
    else
        echo "$behind"
        return 0
    fi
    return 1
}

# Run independent network checks alongside the package refresh. A subshell
# owns the jobs and temp files, so interactive job control is unaffected.
cup() (
    set +m
    source "$TERMUX_CONFIG_PATH/helpers/font.sh" || return 1
    local dir failed=0 rc=0 i val hint entry repo_url repo_name repo_path
    local -a names=("Termux Config")
    dir=$(mktemp -d) || return 1
    trap 'rm -rf -- "$dir"' EXIT
    ( _font_check || rc=$?; echo "$rc" > "$dir/font" ) &
    _git_behind_status "$TERMUX_CONFIG_PATH" "" > "$dir/0" &
    for entry in "${CLONE_REPOS[@]}"; do
        _repo_entry "$entry"
        i=${#names[@]}
        names+=("$repo_name")
        _git_behind_status "$repo_path" "$repo_url" > "$dir/$i" &
    done
    printfc "$NORD_BLUE" "\n>Packages"
    _package_updates || failed=1
    wait
    printfc "$NORD_BLUE" "\n>Martian Mono Font"
    case "$(cat "$dir/font" 2>/dev/null)" in
        0) printfc "$NORD_YELLOW" "Update or repair available. Run 'upfont'." ;;
        1) printfc "$NORD_GREEN" "Up to date." ;;
        *) printfc "$NORD_RED" "Could not check for font updates."; failed=1 ;;
    esac
    for i in "${!names[@]}"; do
        printfc "$NORD_BLUE" "\n>%s" "${names[i]}"
        hint=uprep
        (( i == 0 )) && hint=upc
        val=""
        [[ -s $dir/$i ]] && val=$(<"$dir/$i")
        case "$val" in
            0) printfc "$NORD_GREEN" "Up to date." ;;
            ''|*[!0-9]*) printfc "$NORD_RED" "Could not check (%s)." "${val:-no result}"; failed=1 ;;
            *) printfc "$NORD_YELLOW" "%s new commit(s). Run '%s'." "$val" "$hint" ;;
        esac
    done
    return "$failed"
)

upp() {
    _package_updates || return 1
    # pkg upgrade would refresh a second time.
    if ! apt full-upgrade -y; then
        printfc "$NORD_RED" "Upgrade failed."
        return 1
    fi
    printfc "$NORD_GREEN" "Upgrade complete."
}

upall() {
    local step
    local -a failures=()
    printfc "$NORD_BLUE" "\n>Upgrading Packages"
    for step in upp upfont uprep upc; do
        "$step" || failures+=("$step")
    done
    if (( ${#failures[@]} )); then
        printfc "$NORD_RED" "\nFailed update steps: %s" "${failures[*]}"
        return 1
    fi
    printfc "$NORD_GREEN" "\nAll update steps completed."
}

upc() {
    local before after issue
    printfc "$NORD_BLUE" "\n>Syncing Config"
    if ! issue=$(_git_check_index "$TERMUX_CONFIG_PATH") ||
       ! before=$(git -C "$TERMUX_CONFIG_PATH" rev-parse HEAD) ||
       ! git -C "$TERMUX_CONFIG_PATH" pull --rebase --autostash ||
       ! issue=$(_git_check_index "$TERMUX_CONFIG_PATH") ||
       ! after=$(git -C "$TERMUX_CONFIG_PATH" rev-parse HEAD); then
        printfc "$NORD_RED" "Config sync failed%s." "${issue:+: $issue}"
        return 1
    fi
    if [[ $before != "$after" ]]; then
        printfc "$NORD_YELLOW" "Run 'reload' to apply updated configuration."
    fi
}

uprep() {
    printfc "$NORD_BLUE" "\n>Repo Sync"
    local entry repo_url repo_name repo_path behind issue updated=0 failed=0
    for entry in "${CLONE_REPOS[@]}"; do
        _repo_entry "$entry"
        if ! behind=$(_git_behind_status "$repo_path" "$repo_url"); then
            printfc "$NORD_RED" "Could not check %s (%s)." "$repo_name" "$behind"
            ((failed+=1))
        elif (( behind > 0 )); then
            # The upstream was fetched above. Don't pay for a second fetch.
            issue=""
            if git -C "$repo_path" rebase --autostash '@{u}' &&
               issue=$(_git_check_index "$repo_path"); then
                printfc "$NORD_GREEN" "Updated %s" "$repo_name"
                ((updated+=1))
            else
                printfc "$NORD_RED" "Failed to update %s%s." "$repo_name" "${issue:+: $issue}"
                ((failed+=1))
            fi
        fi
    done
    if (( failed )); then
        printfc "$NORD_RED" "%d repo(s) failed, %d updated." "$failed" "$updated"
        return 1
    elif (( updated == 0 )); then
        printfc "$NORD_GREEN" "All repos up to date."
    else
        printfc "$NORD_GREEN" "%d repo(s) updated." "$updated"
    fi
}

upfont() {
    source "$TERMUX_CONFIG_PATH/helpers/font.sh" || return 1
    printfc "$NORD_BLUE" "\n>Updating Nerd Font"
    local rc=0
    _font_setup || rc=$?
    case "$rc" in
        0) printfc "$NORD_GREEN" "Termux font and four styles in ~/storage/shared/Fonts/MartianMono/ updated." ;;
        1) printfc "$NORD_GREEN" "Termux and shared fonts already up to date." ;;
        4) printfc "$NORD_RED" "Font path occupied. Kept existing files."; return 1 ;;
        5) printfc "$NORD_YELLOW" "Using cached font. Could not check for updates."; return 1 ;;
        6) printfc "$NORD_RED" "Termux font installed. Check storage access and conflicts in ~/storage/shared/Fonts/MartianMono/, then run upfont."; return 1 ;;
        *) printfc "$NORD_RED" "Could not download, verify or link font."; return 1 ;;
    esac
}
