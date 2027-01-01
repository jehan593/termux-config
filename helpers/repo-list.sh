# ==============================================================================
# REPO LIST — shared by setup, reset, cup and uprep
# Format: "url|dest"
#   url  — git clone source (HTTPS)
#   dest — destination directory starting with ~/
# ==============================================================================
CLONE_REPOS=(
    "https://github.com/jehan593/chrome-newtab-dashboard|~/storage/shared/browser-extensions"
    "https://github.com/jehan593/owndroid-policy-files|~/storage/shared/github"
)

# Set repo_url, repo_name and repo_path in the caller.
_repo_entry() {
    local dest
    IFS='|' read -r repo_url dest <<< "$1"
    repo_name=${repo_url##*/}
    repo_name=${repo_name%.git}
    repo_path="${dest/#\~/$HOME}/$repo_name"
}

# Resolve the intentional ~/storage/shared link before comparing Git's
# physical root. Refuse any unexpected links below that mount.
_repo_matches() {
    local path=$1 expected=$2 root origin
    [[ ! -L $path && ! -L ${path%/*} && -d $path/.git && ! -L $path/.git ]] || return 1
    root=$(realpath -e "$path") && [[ $(git -C "$path" rev-parse --show-toplevel) == "$root" ]] || return 1
    origin=$(git -C "$path" remote get-url origin) && [[ ${origin%.git} == "${expected%.git}" ]]
}

_repo_removal_check() (
    local path=$1 expected=$2 status trees commits
    _repo_matches "$path" "$expected" && [[ ! -e $path/.git/modules ]] && cd -P "$path" || return 1
    status=$(git --no-optional-locks status --porcelain --untracked-files=all --ignored --ignore-submodules=none) &&
        [[ -z $status ]] || return 1
    trees=$(git worktree list --porcelain) && [[ $(grep -c '^worktree ' <<< "$trees") == 1 ]] || return 1
    [[ ! -e .git/rebase-merge && ! -e .git/rebase-apply && ! -e .git/MERGE_HEAD &&
       ! -e .git/CHERRY_PICK_HEAD && ! -e .git/REVERT_HEAD && ! -e .git/sequencer ]] || return 1
    status=$(git stash list) && [[ -z $status ]] || return 1
    commits=$(git rev-list -1 HEAD --branches --tags --not --remotes=origin) && [[ -z $commits ]]
)
