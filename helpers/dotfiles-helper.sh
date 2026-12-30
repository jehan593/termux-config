# Shared by setup and reset. Never install editor or package manager backups.
_dotfile_sources() {
    find "$1/home" -type f ! -name '*.bak' ! -name '*.bak.*' \
        ! -name '*~' ! -name '*.orig' ! -name '*.dpkg-*' -print0
}

_owns_link() {
    [[ -L $2 && $(readlink -- "$2") == "$1" ]]
}

# Tools and fonts never take over occupied destinations.
_install_link() {
    _owns_link "$1" "$2" || ln -sT -- "$1" "$2"
}

_remove_link() {
    if _owns_link "$1" "$2"; then rm -- "$2"; fi
}

_link_dotfiles() {
    local config_path="$1" src rel dest moved failed=0
    _DOT_LINKED=()
    _DOT_BACKED_UP=()
    _DOT_CONFLICTS=()
    [[ -d $config_path/home ]] || return 1
    while IFS= read -r -d '' src; do
        rel="${src#"$config_path/home/"}"
        dest="$HOME/$rel"
        _owns_link "$src" "$dest" && continue
        if [[ -L $dest || ( -e $dest && ! -f $dest ) || -e $dest.bak || -L $dest.bak ]]; then
            _DOT_CONFLICTS+=("$rel")
            continue
        fi
        mkdir -p "${dest%/*}" || { failed=1; continue; }
        moved=0
        if [[ -f $dest ]]; then
            mv -T "$dest" "$dest.bak" || { failed=1; continue; }
            moved=1
        fi
        if ln -sT "$src" "$dest"; then
            (( moved )) && _DOT_BACKED_UP+=("$rel")
            _DOT_LINKED+=("$rel")
        else
            failed=1
            if (( moved )); then mv -nT "$dest.bak" "$dest"; fi
        fi
    done < <(_dotfile_sources "$config_path")
    return "$failed"
}

_unlink_dotfiles() {
    local config_path="$1" src rel link failed=0
    _DOT_REMOVED=()
    _DOT_SKIPPED=()
    _DOT_RESTORED=()
    [[ -d $config_path/home ]] || return 1
    while IFS= read -r -d '' src; do
        rel="${src#"$config_path/home/"}"
        link="$HOME/$rel"
        if ! _owns_link "$src" "$link"; then
            _DOT_SKIPPED+=("$link")
            continue
        fi
        if [[ -L $link.bak || ( -e $link.bak && ! -f $link.bak ) ]]; then
            _DOT_SKIPPED+=("$link")
            failed=1
            continue
        fi
        rm -- "$link" || { failed=1; continue; }
        if [[ -f $link.bak ]]; then
            if ! mv -T "$link.bak" "$link"; then
                ln -sT "$src" "$link"
                failed=1
                continue
            fi
            _DOT_RESTORED+=("$rel")
        fi
        _DOT_REMOVED+=("$link")
    done < <(_dotfile_sources "$config_path")
    return "$failed"
}
