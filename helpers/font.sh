# _font_check returns 0 for an available update/repair, 1 for current, 2 offline.
# _font_setup returns 0 installed, 1 current, 2 download/write failure,
# 3 invalid asset, 4 occupied path, 5 cached font used offline,
# 6 private font installed but shared copies incomplete.
source "$TERMUX_CONFIG_PATH/helpers/dotfiles-helper.sh" || return 1
_FONT_DIR="$HOME/.config/termux-config-files/fonts"
_FONT_FILE="$_FONT_DIR/MartianMonoNerdFontMono-Regular.ttf"
_FONT_DEST="$HOME/.termux/font.ttf"
_FONT_ROOT="$HOME/storage/shared/Fonts"
_FONT_SHARED="$_FONT_ROOT/MartianMono"
_FONT_NAMES=(MartianMonoNerdFont{Mono,}-{Regular,Bold}.ttf)

_font_remote_tag() {
    local url
    url=$(curl -fsILo /dev/null --max-time 12 -w '%{url_effective}' \
        https://github.com/ryanoasis/nerd-fonts/releases/latest 2>/dev/null) || return 1
    [[ $url =~ ^https://github\.com/ryanoasis/nerd-fonts/releases/tag/(v[0-9]+(\.[0-9]+)*)$ ]] || return 1
    printf '%s\n' "${BASH_REMATCH[1]}"
}

_font_valid() {
    local digest
    [[ ! -L $_FONT_DIR && -f $_FONT_FILE && -s $_FONT_FILE && ! -L $_FONT_FILE &&
       -f $_FONT_DIR/.sha256 && ! -L $_FONT_DIR/.sha256 ]] || return 1
    digest=$(sha256sum "$_FONT_FILE") && [[ ${digest%% *} == "$(<"$_FONT_DIR/.sha256")" ]]
}

_font_current() {
    [[ -f $_FONT_DIR/.version && ! -L $_FONT_DIR/.version &&
       $(<"$_FONT_DIR/.version") == "$1" ]] && _font_valid
}

# Keep the last exported release and digest in private storage. A failed
# export can then be retried without treating an older copy as a local edit.
_font_shared_matches() {
    local file=$1 record="$_FONT_DIR/.${1##*/}.shared" tag digest actual
    [[ -f $file && ! -L $file && -f $record && ! -L $record ]] || return 1
    read -r tag digest < "$record" || return 1
    [[ -z ${2:-} || $tag == "$2" ]] || return 1
    actual=$(sha256sum "$file") && [[ ${actual%% *} == "$digest" ]]
}

_font_shared_current() {
    local name
    [[ -d $_FONT_SHARED && ! -L $_FONT_ROOT && ! -L $_FONT_SHARED ]] || return 1
    for name in "${_FONT_NAMES[@]}"; do
        _font_shared_matches "$_FONT_SHARED/$name" "$1" || return 1
    done
}

# Move only verified exports from the old flat layout. Leave unrelated
# files, backups and edited copies where the user put them.
_font_migrate_shared() {
    local name old dest
    [[ -d $_FONT_ROOT && ! -L $_FONT_ROOT && ! -L $_FONT_SHARED ]] || return 0
    for name in "${_FONT_NAMES[@]}"; do
        old="$_FONT_ROOT/$name"
        dest="$_FONT_SHARED/$name"
        [[ ! -e $dest && ! -L $dest ]] && _font_shared_matches "$old" || continue
        mkdir -p "$_FONT_SHARED" && mv -nT "$old" "$dest" || return 1
    done
}

_font_export() {
    local src=$1 version=$2 staging=$3 name=${1##*/} tmp digest
    local dest="$_FONT_SHARED/$name" record="$_FONT_DIR/.$name.shared"
    [[ ! -L $dest && ( ! -e $dest || -f $dest ) && ! -L $record &&
       ( ! -e $record || -f $record ) ]] || return 1
    if ! cmp -s "$src" "$dest"; then
        if [[ -e $dest ]] && ! _font_shared_matches "$dest"; then
            if [[ -e $dest.bak || -L $dest.bak ]] ||
               ! cp -nT "$dest" "$dest.bak" || ! cmp -s "$dest" "$dest.bak"; then
                printf 'Could not back up %s. Kept existing font.\n' "$dest" >&2
                return 1
            fi
            printf 'Backed up existing font to %s.bak\n' "$dest"
        fi
        # Rename on the same filesystem so readers never see a partial font.
        tmp=$(mktemp "$_FONT_SHARED/.font.XXXXXXXX") || return 1
        if ! cp "$src" "$tmp" || ! cmp -s "$src" "$tmp" || ! mv -fT "$tmp" "$dest"; then
            rm -f -- "$tmp"
            return 1
        fi
    fi
    digest=$(sha256sum "$src") || return 1
    printf '%s %s\n' "$version" "${digest%% *}" > "$staging" &&
        mv -fT "$staging" "$record"
}

_font_check() {
    local version
    version=$(_font_remote_tag) || return 2
    if _owns_link "$_FONT_FILE" "$_FONT_DEST" && _font_current "$version" &&
       _font_shared_current "$version"; then return 1; fi
    return 0
}

_font_download() (
    local version=$1 tmp extracted digest name failed=0
    local -A files
    tmp=$(mktemp -d "$_FONT_DIR/.download.XXXXXXXX") || return 2
    trap 'rm -rf -- "$tmp"' EXIT
    curl -fsSL --max-time 120 "https://github.com/ryanoasis/nerd-fonts/releases/download/$version/MartianMono.tar.xz" \
        -o "$tmp/font.tar.xz" && tar -xf "$tmp/font.tar.xz" -C "$tmp" || return 2
    # Validate the whole set before replacing any installed font.
    for name in "${_FONT_NAMES[@]}"; do
        extracted=$(find "$tmp" -type f -name "$name" -print -quit) || return 3
        [[ -s $extracted && $(od -An -tx1 -N4 "$extracted" | tr -d ' \n') == 00010000 ]] || return 3
        files[$name]=$extracted
    done
    extracted=${files[${_FONT_FILE##*/}]}
    digest=$(sha256sum "$extracted") || return 2
    printf '%s\n' "${digest%% *}" > "$tmp/hash" && printf '%s\n' "$version" > "$tmp/tag" || return 2

    # Preserve a modified cache file before repairing it. The release marker
    # is published last, once the installed bytes have been verified.
    if [[ -f $_FONT_FILE ]] && ! _font_valid && ! cmp -s "$extracted" "$_FONT_FILE"; then
        [[ ! -e $_FONT_FILE.bak && ! -L $_FONT_FILE.bak ]] &&
            cp -nT "$_FONT_FILE" "$_FONT_FILE.bak" && cmp -s "$_FONT_FILE" "$_FONT_FILE.bak" || return 4
    fi
    mv -fT "$extracted" "$_FONT_FILE" && mv -fT "$tmp/hash" "$_FONT_DIR/.sha256" &&
        _font_valid && mv -fT "$tmp/tag" "$_FONT_DIR/.version" || return 2

    [[ -d $HOME/storage/shared && ! -L $_FONT_ROOT && ! -L $_FONT_SHARED ]] &&
        mkdir -p "$_FONT_SHARED" || return 6
    files[${_FONT_FILE##*/}]=$_FONT_FILE
    for name in "${_FONT_NAMES[@]}"; do
        _font_export "${files[$name]}" "$version" "$tmp/record" || failed=6
    done
    return "$failed"
)

_font_setup() {
    local version path rc=0
    if [[ -e $_FONT_DEST || -L $_FONT_DEST ]]; then
        _owns_link "$_FONT_FILE" "$_FONT_DEST" || return 4
    fi
    [[ ! -L $_FONT_DIR ]] || return 4
    for path in "$_FONT_FILE" "$_FONT_DIR/.version" "$_FONT_DIR/.sha256"; do
        [[ ! -L $path && ( ! -e $path || -f $path ) ]] || return 4
    done
    mkdir -p "$_FONT_DIR" "$HOME/.termux" || return 2
    _font_migrate_shared || return 2
    if ! version=$(_font_remote_tag); then
        _font_valid || return 2
        rc=5
    elif [[ ${1:-} != --force ]] && _font_current "$version" && _font_shared_current "$version"; then
        rc=1
    else
        _font_download "$version" || rc=$?
        (( rc == 0 || rc == 6 )) || return "$rc"
    fi
    _install_link "$_FONT_FILE" "$_FONT_DEST" || return 2
    return "$rc"
}

_font_cleanup() {
    # Shared copies can be in use by other apps. Keep their update records too.
    # Leave unverified, edited or legacy caches for manual review.
    if _font_valid; then
        rm -- "$_FONT_FILE" "$_FONT_DIR/.sha256" "$_FONT_DIR/.version" || return 1
        rmdir --ignore-fail-on-non-empty "$_FONT_DIR" || return 1
    fi
}
