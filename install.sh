#!/usr/bin/env bash
# Links one Claude Code account on Linux to the shared configuration, as install.ps1 does on
# Windows: CLAUDE.md, settings.json and the folders of the configuration, the hooks and the status
# line of this repository, and each skill in the configuration's skills/. It also lets both
# repositories scan their commits for secrets.
#
#   bash install.sh --config <folder of the private configuration>
#   bash install.sh --config <folder> --check     only says what is not right
#
# Everything is looked at before the first link is made. A file or folder that holds something else
# is never touched: it is named, nothing is linked, and the exit code is 1. That includes a
# settings.json Claude Code has saved anew, which replaces the link by a plain file. Only a link
# that points elsewhere is replaced; its old target is said.
# Run it yourself rather than letting an agent do it: which git hooks run is your decision.
# shortcut: one account, ~/.claude itself, until a second login is needed on Linux
set -u
unset CDPATH   # with it, cd prints the folder

if [[ $OSTYPE != linux* ]]; then
    echo "install.sh is for Linux; on Windows run install.ps1" >&2
    exit 1
fi

config= check=0
while (($#)); do
    case $1 in
        --config) config=${2:-}; shift ;;
        --check) check=1 ;;
        *) echo "unknown argument: $1" >&2; config=; break ;;
    esac
    shift
done
if [[ -z $config ]]; then
    echo "usage: bash install.sh --config <folder of the private configuration> [--check]" >&2
    exit 1
fi

root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
hub=$HOME/.claude
problems=()
froms=()
tos=()

# Without settings.json the guards let everything pass, so a missing piece stops the run
if ! config=$(cd "$config" 2> /dev/null && pwd); then
    echo "the configuration folder does not exist" >&2
    exit 1
fi

want() {  # link, target
    if [[ ! -e $2 ]]; then
        problems+=("$2 is missing")
    elif [[ -L $1 ]]; then
        [[ $(readlink -f "$1") == "$(readlink -f "$2")" ]] || { froms+=("$1"); tos+=("$2"); }
    elif [[ ! -e $1 ]] || { [[ -f $1 ]] && cmp -s "$1" "$2"; } || { [[ -d $1 ]] && is_empty "$1"; }; then
        froms+=("$1")
        tos+=("$2")
    else
        problems+=("$1 is in the way: it is no link and differs from $2. Look at it, take over what you need, and move it away")
    fi
}
is_empty() { [[ -z $(ls -A "$1") ]]; }

# A linked parent would take the links to where it points: into the ~/.claude of Windows or into the
# configuration itself
for dir in "$hub" "$hub/skills"; do
    if [[ -L $dir ]]; then
        problems+=("$dir is a link to $(readlink "$dir"). Remove the link; it has to be a folder of its own")
    elif [[ -e $dir && ! -d $dir ]]; then
        problems+=("$dir is no folder. Move it away")
    fi
    # Not further: everything behind the link would look as if it were in the way
    if ((${#problems[@]})); then echo "${problems[0]}" >&2; exit 1; fi
done
# git skips a hook that is not executable
[[ -x $root/.githooks/pre-commit ]] || problems+=("$root/.githooks/pre-commit is missing or not executable")

for name in CLAUDE.md settings.json commands rules agents output-styles; do want "$hub/$name" "$config/$name"; done
for name in hooks statusline; do want "$hub/$name" "$root/$name"; done
for skill in "$config"/skills/*/; do
    [[ -d $skill ]] || continue
    skill=${skill%/}
    want "$hub/skills/${skill##*/}" "$skill"
done

if ((${#problems[@]})); then
    printf '%s\n' "${problems[@]}" >&2
    exit 1
fi

# Scan every commit for secrets; a repository with hooks of its own keeps them
unhooked=()
for repo in "$root" "$config"; do
    [[ -e $repo/.git ]] || continue
    current=$(git -C "$repo" config core.hooksPath)
    [[ $current == "$root/.githooks" ]] && continue
    if [[ -z $current || $current == .githooks || $current == */.githooks ]]; then   # none, or a moved copy
        unhooked+=("$repo")
    else
        echo "$repo keeps its own hooks ($current); its commits are not scanned from here"
    fi
done

command -v gitleaks > /dev/null || echo "gitleaks is not installed: until it is, no commit is scanned for secrets"

if ((!${#froms[@]} && !${#unhooked[@]})); then
    echo "nothing to change"
    exit 0
fi

if ((check)); then
    for i in "${!froms[@]}"; do
        now=
        [[ -L ${froms[i]} ]] && now=" (points to $(readlink "${froms[i]}") now)"
        echo "not linked: ${froms[i]} -> ${tos[i]}$now"
    done
    for repo in "${unhooked[@]}"; do echo "commit hook not set: $repo"; done
    exit 1
fi

mkdir -p "$hub/skills" || exit 1
for i in "${!froms[@]}"; do
    from=${froms[i]}
    if [[ -L $from ]]; then echo "replaced: $from pointed to $(readlink "$from")"; fi
    if [[ -d $from && ! -L $from ]]; then rmdir "$from" || exit 1; fi
    ln -sfn "${tos[i]}" "$from" || exit 1
    echo "linked: $from -> ${tos[i]}"
done
for repo in "${unhooked[@]}"; do
    git -C "$repo" config core.hooksPath "$root/.githooks" || exit 1
    echo "commit hook set: $repo"
done
