# ==============================================================================
# REPO LIST — cloned by setup.sh into ~, removed by reset.sh
# Format: "url|dest"
#   url  — git clone source (HTTPS)
#   dest — destination path relative to $HOME
#
# Add/remove lines here and both setup.sh and reset.sh pick them up.
# ==============================================================================
CLONE_REPOS=(
    "https://github.com/jehan593/chrome-newtab-dashboard|~/storage/shared/browser-extensions"
    "https://github.com/jehan593/owndroid-policy-files|~/storage/shared/github"
)

# Resolve the intentional ~/storage/shared link before comparing Git's
# physical root. Refuse any unexpected links below that mount.
_repo_removal_check() (
    local path=$1 expected=$2 root origin status trees commits
    [[ ! -L $path && ! -L ${path%/*} && -d $path/.git && ! -L $path/.git &&
       ! -e $path/.git/modules ]] || return 1
    root=$(realpath -e "$path") && cd -P "$path" || return 1
    [[ $(git rev-parse --show-toplevel) == "$root" ]] || return 1
    origin=$(git remote get-url origin) && [[ ${origin%.git} == "${expected%.git}" ]] || return 1
    status=$(git --no-optional-locks status --porcelain --untracked-files=all --ignored --ignore-submodules=none) &&
        [[ -z $status ]] || return 1
    trees=$(git worktree list --porcelain) && [[ $(grep -c '^worktree ' <<< "$trees") == 1 ]] || return 1
    [[ ! -e .git/rebase-merge && ! -e .git/rebase-apply && ! -e .git/MERGE_HEAD &&
       ! -e .git/CHERRY_PICK_HEAD && ! -e .git/REVERT_HEAD && ! -e .git/sequencer ]] || return 1
    status=$(git stash list) && [[ -z $status ]] || return 1
    commits=$(git rev-list -1 HEAD --branches --tags --not --remotes=origin) && [[ -z $commits ]]
)
