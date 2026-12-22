# Shared by setup and reset. Never install editor or package manager backups.
_dotfile_sources() {
    find "$1/home" -type f ! -name '*.bak' ! -name '*.bak.*' \
        ! -name '*~' ! -name '*.orig' ! -name '*.dpkg-*' -print0
}

_link_dotfiles() {
    local config_path="$1" src rel dest
    _DOT_LINKED=()
    _DOT_BACKED_UP=()
    _DOT_CONFLICTS=()

    while IFS= read -r -d '' src; do
        rel="${src#"$config_path/home/"}"
        dest="$HOME/$rel"
        if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
            continue
        fi

        mkdir -p "$(dirname "$dest")" || return 1
        if [ -e "$dest" ] || [ -L "$dest" ]; then
            if [ -e "$dest.bak" ] || [ -L "$dest.bak" ]; then
                _DOT_CONFLICTS+=("$rel")
                continue
            fi
            mv -T "$dest" "$dest.bak" || return 1
            _DOT_BACKED_UP+=("$rel")
        fi

        ln -sT "$src" "$dest" || return 1
        _DOT_LINKED+=("$rel")
    done < <(_dotfile_sources "$config_path")
}

_unlink_dotfiles() {
    local config_path="$1" src rel link
    _DOT_REMOVED=()
    _DOT_SKIPPED=()
    _DOT_RESTORED=()

    while IFS= read -r -d '' src; do
        rel="${src#"$config_path/home/"}"
        link="$HOME/$rel"
        if [ ! -L "$link" ] || [ "$(readlink "$link")" != "$src" ]; then
            _DOT_SKIPPED+=("$link")
            continue
        fi

        rm -f "$link" || return 1
        _DOT_REMOVED+=("$link")
        if [ -e "$link.bak" ] || [ -L "$link.bak" ]; then
            mv -T "$link.bak" "$link" || return 1
            _DOT_RESTORED+=("$rel")
        fi
    done < <(_dotfile_sources "$config_path")
}
