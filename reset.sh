#!/data/data/com.termux/files/usr/bin/bash

# ==============================================================================
# TERMUX CONFIG RESET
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
source "$CONFIG_PATH/helpers/wpm-helper.sh"
source "$CONFIG_PATH/helpers/yearwall-helper.sh"
source "$CONFIG_PATH/helpers/shell-helper.sh"
source "$CONFIG_PATH/helpers/repo-list.sh"

SERVICE_BASE_DIR="$PREFIX/var/service"
WPM_CONFIG_DIR="$HOME/.config/termux-config-files/wpm"

# ==============================================================================
# START
# ==============================================================================

printfc "$CYAN" "\n┌────────────────┐"
printfc "$CYAN" "│  Termux Reset  │"
printfc "$CYAN" "└────────────────┘"
printfc "$YELLOW" "This will undo setup changes."
printfc -n "$YELLOW" "Proceed with reset? [y/N]: "
read -r confirm
[[ "$confirm" =~ ^[Yy]$ ]] || { echo -e "\nAborted.\n"; exit 0; }

# ==============================================================================
# 1. REMOVE SYMLINKS
# ==============================================================================

printfc "$BLUE" "\n>Removing Symlinks"

_unlink_dotfiles "$CONFIG_PATH" || _fail "Some dotfiles could not be restored."
for link in "${_DOT_REMOVED[@]}"; do
    printfc "$GREEN" "Removed: %s" "$link"
done
for link in "${_DOT_SKIPPED[@]}"; do
    printfc "$YELLOW" "Skipped: %s" "$link"
done
for rel in "${_DOT_RESTORED[@]}"; do
    printfc "$GREEN" "Restored backup: %s" "$rel"
done

_remove_link "$_FONT_FILE" "$_FONT_DEST" || _fail "Could not remove font link."

# ==============================================================================
# 2. BOOT SCRIPTS & BINARIES
# ==============================================================================
for main_script in "$CONFIG_PATH"/tools/*.sh; do
    name="$(basename "$main_script" .sh)"
    _remove_link "$main_script" "$PREFIX/bin/$name" || _fail "Could not remove tool link %s" "$name"
done

# ==============================================================================
# 2c. PURGE GLOBAL CONFIG PATH SYSTEM ENVIRONMENT
# ==============================================================================

printfc "$BLUE" "\n>System Config Environment Purge"

_generated_file reset "$PREFIX/etc/profile.d/termux_config.sh" _profile_text ||
    _fail "Config profile edited or could not be removed. Check it manually."

# ==============================================================================
# 2d. GIT CREDENTIAL STORE CLEANUP
# ==============================================================================

printfc "$BLUE" "\n>Git Credentials Cleanup"

_git_setting reset credential.helper store credential ||
    _fail "Could not reset Git credential helper."

if [ -f "$HOME/.git-credentials" ]; then
    printfc -n "$YELLOW" "Delete saved git credentials (~/.git-credentials)? [y/N]: "
    read -r confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        rm -f "$HOME/.git-credentials" && printfc "$GREEN" "Saved git credentials removed." || _fail "Could not remove saved credentials."
    else
        printfc "$YELLOW" "Kept ~/.git-credentials."
    fi
else
    printfc "$YELLOW" "No saved git credentials found."
fi

# ==============================================================================
# 3. WPM BACKUP AND REMOVAL
# ==============================================================================

printfc "$BLUE" "\n>Wireproxy Manager(wpm) Removal"

declare -a services=("$SERVICE_BASE_DIR"/*-wpm)
if [[ ! -d "${services[0]}" ]]; then
    printfc "$YELLOW" "No tunnels found."
else
    printfc -n "$YELLOW" "Remove all tunnels and back up config? [y/N]: "
    read -r confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        echo ""
        for s in "${services[@]}"; do
            [[ -d "$s" ]] || continue
            s_name=$(basename "$s")
            if _remove_wpm_tunnel "$s_name" "$WPM_CONFIG_DIR" "$SERVICE_BASE_DIR"; then
                printfc "$GREEN" "Removed %s. Backup: %s" "$s_name" "$_WPM_BACKUP"
            else
                _fail "Could not remove %s. Check service and backups." "$s_name"
                kept_wpm=1
            fi
        done
    else
        printfc "$YELLOW" "Skipped removal."
        kept_wpm=1
    fi
fi

# ==============================================================================
# 3b. SHELL (SHIZUKU) REMOVAL
# ==============================================================================

printfc "$BLUE" "\n>Shizuku Shell (shell) Removal"

if [ -f "$SHELL_RISH" ] || [ -f "$SHELL_DEX" ]; then
    printfc -n "$YELLOW" "Remove the Shizuku rish binaries from %s? [y/N]: " "$PREFIX/bin"
    read -r confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        if _remove_shell_binaries; then
            printfc "$GREEN" "Shizuku rish binaries removed."
        else
            _fail "Some Shizuku rish binaries could not be removed."
        fi
    else
        printfc "$YELLOW" "Skipped rish binary removal."
    fi
else
    printfc "$YELLOW" "No Shizuku rish binaries found."
fi

# ==============================================================================
# 4. YEARWALL REMOVAL
# ==============================================================================

YEARWALL_DIR="$HOME/.config/termux-config-files/yearwall"
YEARWALL_BOOT_SCRIPT="$HOME/.termux/boot/50-yearwall.sh"
YEARWALL_PROFILE_SCRIPT="$PREFIX/etc/profile.d/yearwall-catchup.sh"

if [ -f "$YEARWALL_DIR/yearwall_update.sh" ]; then
    printfc -n "$YELLOW" "Remove setup? [y/N]: "
    read -r confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        echo ""
        if _remove_yearwall_setup "$YEARWALL_DIR" "$YEARWALL_BOOT_SCRIPT" "$CONFIG_PATH/data/wallpaper/wallpaper.png" "$YEARWALL_PROFILE_SCRIPT"; then
            printfc "$GREEN" "Yearwall files removed and default wallpaper restored."
            if command -v crontab &>/dev/null; then
                printfc "$GREEN" "Yearwall schedule removed."
            else
                printfc "$YELLOW" "crontab is missing. Could not remove the Yearwall schedule."
            fi
        else
            _fail "Yearwall removal incomplete. Review the errors above."
            kept_yearwall=1
        fi
    else
        printfc "$YELLOW" "Skipped removal. Wallpaper and boot scripts preserved."
        kept_yearwall=1
    fi
else
    printfc "$YELLOW" "No wallpaper setup found."
fi

# ==============================================================================
# 4b. FONT CACHE CLEANUP
# ==============================================================================

printfc "$BLUE" "\n>Nerd Font Cache Cleanup"

FONT_DIR="$HOME/.config/termux-config-files/fonts"

if [ -d "$FONT_DIR" ]; then
    if [ "$kept_yearwall" = 1 ]; then
        printfc "$YELLOW" "Skipped: font still used by yearwall wallpaper generation."
    else
        _font_cleanup || _fail "Could not clean the font cache."
    fi
else
    printfc "$YELLOW" "No font cache found."
fi

# ==============================================================================
# 4c. TRASH FOLDER (optional)
# ==============================================================================

printfc "$BLUE" "\n>Trash Folder"

TRASH_DIR="$HOME/.trash"
if [ -d "$TRASH_DIR" ]; then
    printfc -n "$YELLOW" "Remove ~/.trash (emptying it permanently)? [y/N]: "
    read -r confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        rm -rf "$TRASH_DIR" && printfc "$GREEN" "Trash folder removed." || _fail "Could not remove trash."
    else
        printfc "$YELLOW" "Skipped trash folder removal."
    fi
else
    printfc "$YELLOW" "No trash folder found."
fi

# ==============================================================================
# 5. SERVICES (optional)
# ==============================================================================

printfc "$BLUE" "\n>Service Termination"

if command -v sv-disable &>/dev/null; then
    printfc -n "$YELLOW" "Disable SSH service? [y/N]: "
    read -r confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        if sv-disable sshd > /dev/null 2>&1; then
            printfc "$GREEN" "SSH disabled."
            _sshd_diversion reset || _fail "Could not undo SSH package diversion."
        else
            _fail "Failed to disable SSH service."
            kept_ssh=1
        fi
    else
        printfc "$YELLOW" "Skipped SSH changes."
        kept_ssh=1
    fi
else
    _fail "termux-services missing."
    kept_ssh=1
fi

# ==============================================================================
# 5b. BOOT SERVICES SCRIPT CLEANUP
# ==============================================================================

printfc "$BLUE" "\n>Boot Services Script Cleanup"

BOOT_SERVICES="$HOME/.termux/boot/10-services.sh"

if [ -f "$BOOT_SERVICES" ]; then
    if [ "$kept_wpm" = 1 ] || [ "$kept_yearwall" = 1 ] || [ "$kept_ssh" = 1 ]; then
        printfc "$YELLOW" "Skipped: still needed to start services for kept setup(s) on boot."
    else
        _generated_file reset "$BOOT_SERVICES" _boot_text || _fail "Boot script edited or could not be removed."
    fi
else
    printfc "$YELLOW" "Boot services script not found."
fi

# ==============================================================================
# 6. NEOVIM CONFIGURATION
# ==============================================================================

printfc "$BLUE" "\n>Neovim Cleanup"
if [ -d "$HOME/.config/nvim" ] && [ -z "$(ls -A "$HOME/.config/nvim")" ]; then
    rmdir "$HOME/.config/nvim" || _fail "Could not remove empty nvim directory."
fi

# ==============================================================================
# 7. REMOVE CLONED REPOS
# ==============================================================================

printfc "$BLUE" "\n>Cloned Repos\n"

for entry in "${CLONE_REPOS[@]}"; do
    IFS='|' read -r repo_url repo_dest _ <<< "$entry"
    repo_path="${repo_dest/#\~/$HOME}"
    repo_name="${repo_url##*/}"
    repo_name="${repo_name%.git}"
    repo_path="$repo_path/$repo_name"

    if [[ -d $repo_path ]]; then
        if ! _repo_removal_check "$repo_path" "$repo_url"; then
            printfc "$YELLOW" "Kept %s. Local work, unexpected checkout or Git check failed." "$repo_name"
            continue
        fi
        printfc -n "$YELLOW" "Remove %s (%s)? [y/N]: " "$repo_name" "${repo_path/#$HOME/\~}"
        read -r confirm
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            if physical=$(realpath -e "$repo_path") && _repo_removal_check "$repo_path" "$repo_url" &&
               rm -rf -- "$repo_path"; then
                _git_setting reset safe.directory "$physical" "$repo_name.safe" ||
                    _fail "Could not remove Git directory registration for %s." "$repo_name"
                printfc "$GREEN" "Removed %s." "$repo_name"
            else
                _fail "Repository changed or removal failed for %s." "$repo_name"
            fi
        else
            printfc "$YELLOW" "Skipping removal of %s." "$repo_name"
        fi
    else
        printfc "$YELLOW" "%s not found, skipping." "$repo_name"
    fi
done

# ==============================================================================
# DONE
# ==============================================================================

echo ""
printfc "$YELLOW" "Note: Uninstall these manually if you no longer use them:"
for pkg in $SETUP_PKGS; do
    keep=""
    if [ "$kept_wpm" = 1 ]; then
        case "$pkg" in
            termux-services|wireproxy|diffutils) keep="wpm" ;;
        esac
    fi
    if [ "$kept_yearwall" = 1 ]; then
        case "$pkg" in
            termux-api|termux-services|imagemagick|cronie)
                [ -n "$keep" ] && keep="$keep, wallpaper" || keep="wallpaper"
                ;;
        esac
    fi
    if [ "$kept_ssh" = 1 ]; then
        case "$pkg" in
            termux-services|openssh)
                [ -n "$keep" ] && keep="$keep, ssh" || keep="ssh"
                ;;
        esac
    fi
    if [ -n "$keep" ]; then
        printfc "$YELLOW" "  - %s (keep — still used by: %s)" "$pkg" "$keep"
    else
        printfc "$YELLOW" "  - %s" "$pkg"
    fi
done
echo ""
_finish Reset
