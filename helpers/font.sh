# _font_check returns 0 for an available update/repair, 1 for current, 2 offline.
# _font_setup returns 0 installed, 1 current, 2 download/write failure,
# 3 invalid asset, 4 occupied path, 5 cached font used offline.
source "$TERMUX_CONFIG_PATH/helpers/dotfiles-helper.sh" || return 1
_FONT_DIR="$HOME/.config/termux-config-files/fonts"
_FONT_FILE="$_FONT_DIR/MartianMonoNerdFontMono-Regular.ttf"
_FONT_DEST="$HOME/.termux/font.ttf"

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

_font_check() {
    local version
    version=$(_font_remote_tag) || return 2
    if _owns_link "$_FONT_FILE" "$_FONT_DEST" && _font_current "$version"; then return 1; fi
    return 0
}

_font_download() (
    local version=$1 tmp extracted digest
    tmp=$(mktemp -d "$_FONT_DIR/.download.XXXXXXXX") || return 2
    trap 'rm -rf -- "$tmp"' EXIT
    curl -fsSL --max-time 120 "https://github.com/ryanoasis/nerd-fonts/releases/download/$version/MartianMono.tar.xz" \
        -o "$tmp/font.tar.xz" && tar -xf "$tmp/font.tar.xz" -C "$tmp" || return 2
    extracted=$(find "$tmp" -type f -name "${_FONT_FILE##*/}" -print -quit) || return 3
    [[ -s $extracted && $(od -An -tx1 -N4 "$extracted" | tr -d ' \n') == 00010000 ]] || return 3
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
    if ! version=$(_font_remote_tag); then
        _font_valid || return 2
        rc=5
    elif [[ ${1:-} != --force ]] && _font_current "$version"; then
        rc=1
    else
        _font_download "$version" || return $?
    fi
    _install_link "$_FONT_FILE" "$_FONT_DEST" || return 2
    return "$rc"
}

_font_cleanup() {
    # Leave unverified, edited or legacy caches for manual review.
    if _font_valid; then
        rm -- "$_FONT_FILE" "$_FONT_DIR/.sha256" "$_FONT_DIR/.version" || return 1
        rmdir --ignore-fail-on-non-empty "$_FONT_DIR" || return 1
    fi
}
