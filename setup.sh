#!/data/data/com.termux/files/usr/bin/bash

# ==============================================================================
# TERMUX CONFIG INSTALLER
# ==============================================================================

CONFIG_PATH="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

[[ -n $PREFIX && -n $HOME && -d $CONFIG_PATH/home && -d $CONFIG_PATH/tools ]] || {
    echo "Run from a complete checkout in Termux." >&2
    exit 1
}
export TERMUX_CONFIG_PATH="$CONFIG_PATH"
export SVDIR="$PREFIX/var/service"
source "$CONFIG_PATH/helpers/setup-state.sh"
source "$CONFIG_PATH/helpers/colors-standard.sh"
source "$CONFIG_PATH/helpers/printer.sh"
source "$CONFIG_PATH/helpers/pkg-list.sh"
source "$CONFIG_PATH/helpers/font.sh"
source "$CONFIG_PATH/helpers/repo-list.sh"

# ==============================================================================
# START
# ==============================================================================

printfc "$CYAN" "\n┌────────────────────┐"
printfc "$CYAN" "│  Termux Installer  │"
printfc "$CYAN" "└────────────────────┘"

# ==============================================================================
# 0. PREREQUISITES CHECK
# ==============================================================================

printfc "$BLUE" "\n>Prerequisites Check"

printfc "$YELLOW" "Ensure all of the following are installed via F-Droid or GitHub Releases (NOT Play Store):"
echo -e "  - Termux, Termux:API, Termux:Boot, and Termux:Styling"
printfc "$YELLOW" "Select a single repository mirror via 'termux-change-repo' (not mandatory but recommended)"
echo ""

read -r -p "Are these ready? [y/N] " prereq_confirm
case "$prereq_confirm" in
    [yY]|[yY][eE][sS])
        printfc "$GREEN" "Prerequisites ready."
        ;;
    *)
        printfc "$RED" "Aborted."
        exit 1
        ;;
esac

# ==============================================================================
# 0b. Storage Permission
# ==============================================================================

if [ ! -d ~/storage ]; then
    termux-setup-storage
    printfc "$YELLOW" "Allow storage access in prompt..."
    # Wait for the directory to appear instead of a fixed sleep — returns as
    # soon as permission is granted (up to 30s, then continues anyway).
    for i in $(seq 1 30); do
        [ -d ~/storage ] && break
        sleep 1
    done
fi
if [ -d ~/storage ]; then
    printfc "$GREEN" "Storage configured."
else
    _fail "Storage access not granted."
fi

# ==============================================================================
# 1. DEPENDENCIES
# ==============================================================================

printfc "$BLUE" "\n>Installing Dependencies"

pkg update -y -o Dpkg::Use-Pty=0 -o APT::Update::Error-Mode=any || {
    _fail "Could not refresh the package list. Try running setup again."
}

# Collect missing packages first, then install them in a single apt
# transaction — one 'pkg install' per package would pay the full apt startup
# cost for each one.
missing=""
for pkg in $SETUP_PKGS; do
    if [[ $(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null) == *" ok installed" ]]; then
        printfc "$GREEN" "%s already installed." "$pkg"
    else
        missing+="$pkg "
    fi
done

if [ -n "$missing" ]; then
    if pkg install -y $missing; then
        printfc "$GREEN" "Installed: %s" "$missing"
    else
        # Batch failed: retry one by one so a single bad package doesn't
        # mask the ones that would otherwise succeed.
        for pkg in $missing; do
            if pkg install -y "$pkg"; then
                printfc "$GREEN" "Installed %s" "$pkg"
            else
                _fail "Failed to install %s" "$pkg"
            fi
        done
    fi
fi

# ==============================================================================
# 2. DOTFILE LINKS
# ==============================================================================

printfc "$BLUE" "\n>Linking Configuration Files"

_link_dotfiles "$CONFIG_PATH" || _fail "Could not link all dotfiles."
for rel in "${_DOT_CONFLICTS[@]}"; do
    _fail "Kept conflicting path or backup for %s" "$rel"
done
for rel in "${_DOT_BACKED_UP[@]}"; do
    printfc "$YELLOW" "Backed up existing file: %s -> %s.bak" "$rel" "$rel"
done
for rel in "${_DOT_LINKED[@]}"; do
    printfc "$GREEN" "Linked: %s" "$rel"
done

# ==============================================================================
# 2b. EXPORT GLOBAL CONFIG PATH SYSTEM-WIDE
# ==============================================================================

printfc "$BLUE" "\n>Configuring Global Environment Variables"

_generated_file setup "$PREFIX/etc/profile.d/termux_config.sh" _profile_text ||
    _fail "Could not install config profile. Check for an existing or edited file."

# ==============================================================================
# 2c. GIT CREDENTIAL STORE
# ==============================================================================

printfc "$BLUE" "\n>Git Credentials"

_git_setting setup credential.helper store credential ||
    _fail "Could not configure Git credential helper."

# ==============================================================================
# 3. TEALDEER
# ==============================================================================

printfc "$BLUE" "\n>Tealdeer (tldr) Cache"

if command -v tldr &>/dev/null; then
    if tldr --update; then
        printfc "$GREEN" "tldr cache updated."
    else
        _fail "tldr cache update failed."
    fi
else
    _fail "Missing tldr binary."
fi

# ==============================================================================
# 4. SERVICE & BOOT SETUP
# ==============================================================================

printfc "$BLUE" "\n>Services & Boot Setup"

_generated_file setup "$HOME/.termux/boot/10-services.sh" _boot_text ||
    _fail "Could not install service startup script. Check for an existing or edited file."
_sshd_diversion setup || _fail "Could not protect SSH autostart from package updates."
if _enable_ssh; then
    printfc "$GREEN" "SSH enabled and running."
else
    _fail "SSH failed to start. Check with 'sv status sshd'."
fi

# ==============================================================================
# 5. GLOBAL SCRIPTS
# ==============================================================================

printfc "$BLUE" "\n>Mapping Global Scripts"

for main_script in "$CONFIG_PATH"/tools/*.sh; do
    name="$(basename "$main_script" .sh)"
    if [[ -f $main_script ]] && { [[ -x $main_script ]] || chmod +x "$main_script"; } &&
       _install_link "$main_script" "$PREFIX/bin/$name"; then
        printfc "$GREEN" "Mapped %s." "$name"
    else
        _fail "Cannot map %s. Check permissions and existing files." "$name"
    fi
done

# ==============================================================================
# 6. SECURITY CHECK
# ==============================================================================

printfc "$BLUE" "\n>Password Configuration"

if [[ ! -f $HOME/.termux_authinfo ]]; then
    printfc "$YELLOW" "Set a password:"
    passwd || _fail "Could not set the Termux password. Retry with passwd."
fi

# ==============================================================================
# 7. WALLPAPER
# ==============================================================================

printfc "$BLUE" "\n>Applying Wallpaper"

WALLPAPER="$CONFIG_PATH/data/wallpaper/wallpaper.png"
if [ -f "$WALLPAPER" ]; then
    if termux-wallpaper -f "$WALLPAPER"; then
        # Preserve the lock-screen wallpaper when yearwall is installed.
        if [ ! -f "$HOME/.config/termux-config-files/yearwall/yearwall_update.sh" ]; then
            termux-wallpaper -f "$WALLPAPER" -l || _fail "Failed to apply lock screen wallpaper."
        fi
        printfc "$GREEN" "Home wallpaper applied."
    else
        _fail "Failed to apply wallpaper."
    fi
else
    _fail "Missing wallpaper.png"
fi

# ==============================================================================
# 8. FONT
# ==============================================================================

printfc "$BLUE" "\n>Downloading Nerd Font"

_font_setup
case $? in
    0) printfc "$GREEN" "Termux font installed and four styles copied to ~/storage/shared/Fonts/MartianMono/." ;;
    1) printfc "$GREEN" "Termux and shared fonts already up to date." ;;
    4) _fail "Font path occupied. Kept existing files." ;;
    5) _fail "Using cached font. Could not verify latest version." ;;
    6) _fail "Termux font installed. Check storage access and conflicts in ~/storage/shared/Fonts/MartianMono/, then run upfont." ;;
    *) _fail "Failed to download, verify or link the font." ;;
esac

# ==============================================================================
# 9. CLONE REPOS
# ==============================================================================

printfc "$BLUE" "\n>Cloning Repos\n"

for entry in "${CLONE_REPOS[@]}"; do
    IFS='|' read -r repo_url repo_dest <<< "$entry"
    repo_path="${repo_dest/#\~/$HOME}"
    repo_name="${repo_url##*/}"
    repo_name="${repo_name%.git}"
    repo_path="$repo_path/$repo_name"

    if [ -d "$repo_path/.git" ]; then
        printfc "$GREEN" "%s already cloned at %s" "$repo_name" "${repo_path/#$HOME/\~}"
    elif [ -e "$repo_path" ]; then
        _fail "Destination %s already exists, skipping %s" "${repo_path/#$HOME/\~}" "$repo_name"
    elif [ ! -d "$HOME/storage/shared" ]; then
        _fail "Shared storage not available, skipping %s." "$repo_name"
    else
        printfc "$YELLOW" "Cloning %s..." "$repo_name"
        if git clone --depth 1 "$repo_url" "$repo_path"; then
            physical=$(realpath -e "$repo_path") &&
                _git_setting setup safe.directory "$physical" "$repo_name.safe" ||
                _fail "Could not register Git directory for %s" "$repo_name"
            printfc "$GREEN" "Cloned %s to %s" "$repo_name" "${repo_path/#$HOME/\~}"
        else
            _fail "Failed to clone %s." "$repo_url"
        fi
    fi
done

# ==============================================================================
# DONE
# ==============================================================================

_finish Setup
