#!/usr/bin/env bash
# Tests for install.sh: each case installs into a made-up home with a made-up configuration.
# Linux only, as install.sh is. Run: bash scripts/install.test.sh
[[ $OSTYPE == linux* ]] || { echo "Linux only"; exit 1; }
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null
# A gitleaks that finds something in every commit
mkdir "$tmp/bin"
printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/gitleaks"
chmod +x "$tmp/bin/gitleaks"
PATH=$tmp/bin:/usr/bin:/bin
# The tools install.sh needs and nothing else, as gitleaks may come from the system's own package
mkdir "$tmp/few"
for tool in bash cat cmp dirname git ln ls mkdir readlink rmdir grep; do ln -s "$(command -v "$tool")" "$tmp/few/"; done
fail=0
run=0
ok() {  # name, then a command that has to succeed
    local name=$1
    shift
    run=$((run + 1))
    "$@" || { fail=$((fail + 1)); echo "FAIL $name"; }
}
no() { ! "$@"; }
links() { [[ $(readlink "$1") == "$2" ]]; }
says() { grep -qF -- "$1" "$tmp/out"; }
exits() {  # expected exit, arguments of install.sh
    local want=$1 got
    shift
    bash "$tools/install.sh" "$@" > "$tmp/out" 2>&1
    got=$?
    [[ $got == "$want" ]] || { echo "exit $got instead of $want: $(cat "$tmp/out")"; return 1; }
}
fresh() {  # a new home, configuration and copy of this repository
    base=$tmp/$1
    export HOME=$base/home
    config=$base/config
    tools=$base/tools
    hub=$HOME/.claude
    mkdir -p "$HOME" "$config"/{commands,rules,agents,output-styles,skills/one,skills/two} \
        "$tools"/{hooks,statusline,.githooks}
    cp "$root/install.sh" "$tools/"
    cp "$root/.githooks/pre-commit" "$tools/.githooks/"
    chmod +x "$tools/.githooks/pre-commit"
    echo rules > "$config/CLAUDE.md"
    echo '{"a":1}' > "$config/settings.json"
    echo licence > "$config/skills/LICENSE"
    git init -q "$config"
    git init -q "$tools"
}

fresh first
ok 'a fresh home is linked' exits 0 --config "$config"
for name in CLAUDE.md settings.json commands rules agents output-styles; do
    ok "$name points into the configuration" links "$hub/$name" "$config/$name"
done
for name in hooks statusline; do ok "$name points into this repository" links "$hub/$name" "$tools/$name"; done
for name in one two; do ok "the skill $name is linked" links "$hub/skills/$name" "$config/skills/$name"; done
ok 'a plain file among the skills is no skill' no test -e "$hub/skills/LICENSE"
for repo in "$config" "$tools"; do
    ok "$repo scans its commits" test "$(git -C "$repo" config core.hooksPath)" = "$tools/.githooks"
done
ok 'a second run is fine' exits 0 --config "$config"
ok 'a second run says so' says 'nothing to change'
ok '--check agrees' exits 0 --config "$config" --check
ok 'a relative configuration folder works' eval 'cd "$base" && exits 0 --config config'

commit() { git -C "$config" -c user.name=t -c user.email=t@example.org commit -q --allow-empty -m x 2> /dev/null; }
ok 'a commit with a finding is refused' no commit
if git -C "$root" ls-files --error-unmatch .githooks/pre-commit > /dev/null 2>&1; then
    ok 'the commit hook is executable in a clone' grep -q ^100755 <(git -C "$root" ls-files -s .githooks/pre-commit)
else
    echo "not checked, no clone: the file mode of .githooks/pre-commit"
fi

fresh hook-mode
chmod -x "$tools/.githooks/pre-commit"
ok 'a hook git would skip stops the run' exits 1 --config "$config"
ok 'it is named' says .githooks/pre-commit
ok 'no link was made' no test -e "$hub"

fresh no-gitleaks
saved_path=$PATH
PATH=$tmp/few
ok 'without gitleaks the links are made' exits 0 --config "$config"
ok 'and the missing scan is said' says 'gitleaks is not installed'
ok '--check says it as well' eval 'exits 0 --config "$config" --check && says "gitleaks is not installed"'
PATH=$saved_path

fresh check
ok '--check on a fresh home fails' exits 1 --config "$config" --check
ok '--check creates nothing' no test -e "$hub"
ok '--check leaves the hooks path alone' no git -C "$config" config core.hooksPath

fresh wrong-link
mkdir -p "$hub"
ln -s /nowhere "$hub/rules"
ok 'a wrong link is replaced' exits 0 --config "$config"
ok 'it points right' links "$hub/rules" "$config/rules"

fresh other-link
mkdir -p "$hub"
echo dotfiles > "$base/CLAUDE.md"
ln -s "$base/CLAUDE.md" "$hub/CLAUDE.md"
ok '--check says where a link of the user points now' eval 'exits 1 --config "$config" --check; says "$base/CLAUDE.md"'
ok 'a link of the user is replaced' exits 0 --config "$config"
ok 'its old target is said' says "$base/CLAUDE.md"
ok 'the old target stays' test "$(cat "$base/CLAUDE.md")" = dotfiles

fresh relative-link
exits 0 --config "$config"
ln -sfn ../../config/rules "$hub/rules"
ok 'a right link in another spelling is right' exits 0 --config "$config" --check

fresh hub-is-link
mkdir "$base/elsewhere"
ln -s "$base/elsewhere" "$hub"
ok 'a ~/.claude that is a link stops the run' exits 1 --config "$config"
ok 'its target is named' says "$base/elsewhere"
ok 'nothing was made there' test -z "$(ls -A "$base/elsewhere")"

fresh skills-is-link
mkdir -p "$hub"
echo skill > "$config/skills/one/SKILL.md"
ln -s "$config/skills" "$hub/skills"
ok 'a linked skills folder stops the run' exits 1 --config "$config"
ok 'nothing behind the link is called in the way' no says 'is in the way'
ok 'the skills stay folders' no test -L "$config/skills/one"
ok 'nothing else was linked' no test -e "$hub/hooks"

fresh skills-is-file
mkdir -p "$hub"
echo x > "$hub/skills"
ok 'a file called skills stops the run' exits 1 --config "$config"
ok 'it is named' says "$hub/skills"

fresh changed
mkdir -p "$hub"
echo '{"a":2}' > "$hub/settings.json"
ok 'a changed settings.json stops the run' exits 1 --config "$config"
ok 'it is named' says "$hub/settings.json"
ok 'it stays as it was' test "$(cat "$hub/settings.json")" = '{"a":2}'
ok 'nothing else was linked' no test -e "$hub/hooks"

fresh same
mkdir -p "$hub/commands"
cp "$config/settings.json" "$hub/"
ok 'an identical file and an empty folder give way' exits 0 --config "$config"
ok 'the file is a link now' links "$hub/settings.json" "$config/settings.json"
ok 'the folder is a link now' links "$hub/commands" "$config/commands"

fresh full
mkdir -p "$hub/rules"
echo mine > "$hub/rules/mine.md"
ok 'a folder with files stops the run' exits 1 --config "$config"
ok 'its file stays' test -f "$hub/rules/mine.md"

fresh own-skill
mkdir -p "$hub/skills/mine"
ok 'a skill of the user is no obstacle' exits 0 --config "$config"
ok 'it stays' test -d "$hub/skills/mine"

fresh no-settings
rm "$config/settings.json"
ok 'a configuration without settings.json stops the run' exits 1 --config "$config"
ok 'it is named there' says "$config/settings.json"
ok 'no link was made' no test -e "$hub"

fresh own-hooks
git -C "$config" config core.hooksPath .husky
ok 'hooks of its own are kept' exits 0 --config "$config"
ok 'the path is unchanged' test "$(git -C "$config" config core.hooksPath)" = .husky
ok 'they are named' says .husky

fresh moved
git -C "$config" config core.hooksPath /old/place/claude-setup/.githooks
ok 'the hooks path of a moved copy is set anew' exits 0 --config "$config"
ok 'it points here' test "$(git -C "$config" config core.hooksPath)" = "$tools/.githooks"

fresh inside
rm -rf "$config/.git"
git init -q "$base"
ok 'a configuration inside another repository is linked' exits 0 --config "$config"
ok 'the other repository keeps its hooks path' no git -C "$base" config core.hooksPath

fresh cdpath
ok 'CDPATH does no harm' eval 'cd "$base" && CDPATH=$base exits 0 --config config'

fresh usage
ok 'without a configuration it explains itself' exits 1
ok 'and names the option' says --config

echo "$run cases, $fail failed"
((fail == 0))
