#!/usr/bin/env bash
# Checks the result of stowing the public dotfiles on a Linux machine.
# Runs as the last step of test/debian/trixie/Dockerfile.slim (as an unprivileged
# user), but works on any Linux machine where the dotfiles are stowed:  bash verify.sh
#
# Checks that guard a bug that was fixed once say so in a comment.
# SC2088: a quoted ~ is literal on purpose; git prints user.signingkey unexpanded.
# shellcheck disable=SC2088
set -u

# shellcheck source=../../lib.sh
# shellcheck disable=SC1091
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"

echo "== shell"

# Guards the Linux guard in .zshenv: /opt/homebrew/bin/brew does not exist here.
expect "zsh starts without errors" "" "$(zsh -c true 2>&1)"

echo "== ssh"

check "ssh parses the merged config" ssh -G shop

# Guards UseKeychain: OpenSSH on Linux rejects it unless IgnoreUnknown precedes it.
expect "ssh -G prints no warnings" "" "$(ssh_warnings shop)"

# Guards the host order in ~/.ssh/config: the short name and the FQDN must resolve alike.
expect "shop and its FQDN use the same user" "suhlig" "$(ssh_g shop user)"
expect "shop and its FQDN use the same user (FQDN)" "suhlig" "$(ssh_g shop.tailnet-204f.ts.net user)"
for host in neon neon.tailnet-204f.ts.net speisehof.de www.speisehof.de nowak-reisen.de; do
  expect "$host uses aishe" "aishe" "$(ssh_g "$host" user)"
done
expect "other tailnet hosts use suhlig" "suhlig" "$(ssh_g foo.tailnet-204f.ts.net user)"

# Git does not use ssh for GitHub, so ~/.ssh/config has nothing to say about it.
expect "no ssh block for github.com" "" "$(ssh_g github.com identityfile | grep identities/)"

echo "== git"

check "~/.gitconfig is a real file" test -f "$HOME/.gitconfig" -a ! -L "$HOME/.gitconfig"
check "~/.gitconfig.d/00-default.conf is stowed" test -e "$HOME/.gitconfig.d/00-default.conf"

cd "$TEST_TMP" || exit 1

repo "$TEST_TMP/r-default" https://github.com/suhlig/example.git
expect "default e-mail" "steffen@familie-uhlig.net" "$(git -C "$TEST_TMP/r-default" config user.email)"
expect "commits are signed with ssh" "ssh" "$(git -C "$TEST_TMP/r-default" config gpg.format)"
expect "signing is on by default" "true" "$(git -C "$TEST_TMP/r-default" config commit.gpgsign)"
expect "signing key is the personal one" "~/.ssh/identities/suhlig/id_ed25519.pub" "$(git -C "$TEST_TMP/r-default" config user.signingkey)"
expect "allowedSignersFile is defined once" "1" "$(git config --global --includes --get-all gpg.ssh.allowedsignersfile | wc -l | tr -d ' ')"
check "~/.ssh/git-signers lists a key" grep -q ssh-ed25519 "$HOME/.ssh/git-signers"

echo "== GitHub over https"

# Guards the https-only setup: old clones and tools with ssh URLs must end up on https.
for host in github.com gist.github.com; do
  for url in "git@$host:foo/bar.git" "ssh://git@$host/foo/bar.git" "https://$host/foo/bar.git"; do
    expect "$url: is rewritten to https" "https://$host/foo/bar.git" "$(git ls-remote --get-url "$url")"
  done
done

# Guards the helper chain: only gh may supply credentials. An osxkeychain helper from
# the system gitconfig would run first and could hand out the wrong account's token.
for host in github.com gist.github.com; do
  expect "$host credentials come from gh only" "!gh-git-credential" \
    "$(git -C "$TEST_TMP/r-default" config --get-urlmatch credential.helper "https://$host")"
  expect "$host: the default gh account is suhlig" "suhlig" \
    "$(git -C "$TEST_TMP/r-default" config --get-urlmatch credential.username "https://$host")"
done
check "the gh credential helper is stowed and executable" test -x "$HOME/bin/gh-git-credential"

# Guards gh 2.105+: `gh auth git-credential` serves only the active account and exits
# silently for any other username. The helper must then fall back to `gh auth token
# --user`. A stub stands in for gh: nerab is active, suhlig is logged in but not active.
stub=$TEST_TMP/stub
mkdir -p "$stub"
cat > "$stub/gh" <<'STUB'
#!/bin/sh
case "$1 $2" in
  "auth git-credential")
    request=$(cat)
    case $request in
      *username=*)
        case $request in
          *username=nerab*) printf 'username=nerab\npassword=active-token\n' ;;
          *) exit 1 ;;
        esac ;;
      *) printf 'username=nerab\npassword=active-token\n' ;;
    esac ;;
  "auth token")
    user= host=
    shift 2
    while [ $# -gt 0 ]; do
      case $1 in
        --user) user=$2; shift 2 ;;
        --hostname) host=$2; shift 2 ;;
        *) shift ;;
      esac
    done
    [ "$host" = github.com ] || exit 1
    printf '%s-token\n' "$user" ;;
  "auth status")
    printf 'active account\n' ;;
  *)
    printf 'GH_TOKEN=%s\n' "${GH_TOKEN:-}" ;;
esac
STUB
chmod +x "$stub/gh"

helper() { PATH="$stub:$PATH" "$HOME/bin/gh-git-credential" get; }

expect "helper uses gh's answer for the active account" $'username=nerab\npassword=active-token' \
  "$(printf 'protocol=https\nhost=github.com\nusername=nerab\n\n' | helper)"
expect "helper serves the requested non-active account" $'username=suhlig\npassword=suhlig-token' \
  "$(printf 'protocol=https\nhost=github.com\nusername=suhlig\n\n' | helper)"
expect "helper authenticates gists against the API host" $'username=suhlig\npassword=suhlig-token' \
  "$(printf 'protocol=https\nhost=gist.github.com\nusername=suhlig\n\n' | helper)"
check "helper stays quiet for store and erase" sh -c "\"$HOME/bin/gh-git-credential\" store && \"$HOME/bin/gh-git-credential\" erase"
# The container has no system-level osxkeychain, so simulate one: it must not run.
printf '[credential]\n  helper = !echo SYSTEM-HELPER-RAN >&2; true\n' > "$TEST_TMP/system-gitconfig"
out=$(cd "$TEST_TMP/r-default" && printf 'protocol=https\nhost=github.com\n\n' \
  | PATH="$HOME/bin:$PATH" GIT_CONFIG_SYSTEM="$TEST_TMP/system-gitconfig" GIT_TERMINAL_PROMPT=0 git credential fill 2>&1)
case $out in
  *SYSTEM-HELPER-RAN*) fail "a system-level credential helper does not run before gh" "$out" ;;
  *) pass "a system-level credential helper does not run before gh" ;;
esac
expect "no ssh command is configured anywhere" "" "$(git -C "$TEST_TMP/r-default" config core.sshcommand)"

echo "== identities per directory"

# Guards the gitdir rules: the checkout location alone selects the identity and the gh
# account (credential.username). Aishe's and nerab's tokens are never on this machine;
# these checks only look at the configuration.
org_check() {
  local dir=$1 email=$2 account=$3 gpgsign=$4
  mkdir -p "$dir/.." || fail "can create $dir"
  repo "$dir" https://github.com/some/repo.git
  expect "$dir: e-mail" "$email" "$(git -C "$dir" config user.email)"
  expect "$dir: gh account" "$account" "$(git -C "$dir" config --get-urlmatch credential.username https://github.com)"
  expect "$dir: gpgsign" "$gpgsign" "$(git -C "$dir" config commit.gpgsign)"
  expect "$dir: gh is the only credential helper" "!gh-git-credential" "$(git -C "$dir" config --get-urlmatch credential.helper https://github.com)"
}

org_check ~/git/github.com/nerab/pairing "nerab@gmx.at" nerab true
org_check ~/git/github.com/nowak-reisen/x "aishe.drechsler@speisehof.de" aidrechs false
org_check ~/git/github.com/speisehof/x "aishe.drechsler@speisehof.de" aidrechs false
org_check ~/git/github.com/suhlig/x "steffen@familie-uhlig.net" suhlig true

echo "== gh account per directory"

# Guards that gh itself, not only git, follows the checkout: its API calls use the
# active keyring account and ignore credential.username, so ~/bin/gh sets GH_TOKEN
# from the repository's configured account. The stub above answers `auth token` for
# each logged-in user (nerab is active) and prints the token it was handed.
check "the gh wrapper is stowed and executable" test -x "$HOME/bin/gh"

gh_run() {
  local dir=$1
  shift
  (cd "$dir" && PATH="$stub:$PATH" "$HOME/bin/gh" "$@")
}

expect "gh uses the org account in a speisehof checkout" "GH_TOKEN=aidrechs-token" \
  "$(gh_run ~/git/github.com/speisehof/x pr list)"
expect "gh uses the org account in a nowak-reisen checkout" "GH_TOKEN=aidrechs-token" \
  "$(gh_run ~/git/github.com/nowak-reisen/x pr list)"
expect "gh uses the org account in a nerab checkout" "GH_TOKEN=nerab-token" \
  "$(gh_run ~/git/github.com/nerab/pairing pr list)"
expect "gh uses the default account elsewhere" "GH_TOKEN=suhlig-token" \
  "$(gh_run "$TEST_TMP/r-default" pr list)"
expect "gh keeps its active account outside a repository" "GH_TOKEN=" \
  "$(gh_run "$TEST_TMP" pr list)"
expect "gh auth is passed through untouched" "active account" \
  "$(gh_run ~/git/github.com/speisehof/x auth status)"
expect "an explicit GH_TOKEN wins" "GH_TOKEN=given" \
  "$(cd ~/git/github.com/speisehof/x && GH_TOKEN=given PATH="$stub:$PATH" "$HOME/bin/gh" pr list)"

# A worktree of an organisation's repository lives next to it and must get the same identity.
git -C ~/git/github.com/nowak-reisen/x -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init \
  && git -C ~/git/github.com/nowak-reisen/x worktree add -q ../x-branch -b branch
expect "worktree of an organisation repo: e-mail" "aishe.drechsler@speisehof.de" "$(git -C ~/git/github.com/nowak-reisen/x-branch config user.email)"

echo "== tmuxify"

check "tmuxify is stowed and executable" test -x "$HOME/bin/tmuxify"

# Guards the directory argument: an existing directory starts a session even when
# zoxide does not know it yet. tmux and pgrep are stubbed so no real server is
# touched, and zoxide points at another directory, so a regression that delegates
# to it shows up as the wrong path in the output.
tmux_stub=$TEST_TMP/tmux-stub
mkdir -p "$tmux_stub" "$TEST_TMP/projects/my.project" "$TEST_TMP/projects/from-zoxide" "$TEST_TMP/projects/smugproj"
touch "$TEST_TMP/projects/smugproj/.smug.yml"
cat > "$tmux_stub/tmux" <<'STUB'
#!/bin/sh
printf '%s\n' "$*"
STUB
cat > "$tmux_stub/pgrep" <<'STUB'
#!/bin/sh
exit 1
STUB
cat > "$tmux_stub/zoxide" <<STUB
#!/bin/sh
case "\$1" in
  query) printf '%s\n' "$TEST_TMP/projects/from-zoxide" ;;
  add) printf '%s\n' "\$*" >> "$TEST_TMP/zoxide-add.log" ;;
esac
STUB
cat > "$tmux_stub/smug" <<'STUB'
#!/bin/sh
printf '%s\n' "$*"
STUB
chmod +x "$tmux_stub/tmux" "$tmux_stub/pgrep" "$tmux_stub/zoxide" "$tmux_stub/smug"

tmuxify() { (cd "$TEST_TMP" && TMUX='' PATH="$tmux_stub:$PATH" "$HOME/bin/tmuxify" "$@"); }

# The relative argument also proves the path is resolved to an absolute one, which
# tmux -c needs because it resolves relative paths against the server's cwd.
expect "an existing directory wins over zoxide" \
  "new-session -s my_project -c $TEST_TMP/projects/my.project" "$(tmuxify projects/my.project)"
# A jump via tmuxify must register the target in zoxide, which would otherwise
# only see directories this shell cd's into (zoxide's chpwd hook).
expect "the selected directory is added to zoxide" \
  "add -- $TEST_TMP/projects/my.project" "$(cat "$TEST_TMP/zoxide-add.log" 2>/dev/null)"
rm -f "$TEST_TMP/zoxide-add.log"
expect "a name zoxide knows still works" \
  "new-session -s from-zoxide -c $TEST_TMP/projects/from-zoxide" "$(tmuxify from-zoxide)"
expect "a name zoxide knows still gets added" \
  "add -- $TEST_TMP/projects/from-zoxide" "$(cat "$TEST_TMP/zoxide-add.log" 2>/dev/null)"
expect "a directory with .smug.yml starts smug there" "start -f .smug.yml -a" "$(tmuxify projects/smugproj)"

finish
