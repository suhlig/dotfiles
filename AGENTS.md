# Dotfiles Management

This repo is a GNU Stow package tree, checked out at `~/git/github.com/suhlig/dotfiles` and stowed into `$HOME`. To apply (or re-apply) all dotfiles after adding or changing files:

```
stow --target="$HOME" --restow common osx --ignore .DS_Store
```

The `--target="$HOME"` flag is required: GNU Stow defaults to the parent of the repo, which here is `~/git/github.com/suhlig` rather than your home directory, so a bare `stow common osx` would scatter the dotfiles next to the checkout instead of into `$HOME`. The `--ignore .DS_Store` flag is required: Finder creates `.DS_Store` files both in the repo packages and in `$HOME`, and plain `stow common` aborts with a conflict between them instead of stowing anything.

## SSH configuration

ssh is for servers only; git never uses it for GitHub. `common/.ssh` tracks configuration only: `config` and `git-signers` (public key material). Private keys, `known_hosts` and `authorized_keys` stay in `~/.ssh` untracked; the whitelist at the bottom of `.gitignore` keeps it that way, so a key that ever lands inside `common/.ssh` cannot be committed. Runtime files such as `agent/` sockets, `known_hosts` or `identities/` must not exist inside `common/.ssh` in the checkout either: Stow would link them into `~/.ssh`. Delete them if they show up there.

`~/.ssh/config` sets `IgnoreUnknown UseKeychain` in `Host *` so the same file works on Linux. Order matters in it: the first value wins, so `Host shop` and the `Host neon ...` block have to stay above the `*.tailnet-204f.ts.net` wildcard. Check the merged result with `ssh -G <host>`. Hosts that pin an `IdentityFile` need at least its `.pub` on disk (`~/.ssh/identities/<name>/id_ed25519.pub`): with `IdentitiesOnly yes` and an agent such as 1Password, ssh offers only agent keys that match such a file; without it no key is offered and the login fails.

The first thing `~/.ssh/config` does is `Include ~/.ssh/config.work`, an optional overlay that `dotfiles-ibm` provides. ssh skips it silently if it is missing.

## Git configuration

GitHub is reached over https only, and `gh` is the only source of credentials. Do not add `core.sshCommand`, `url.*.insteadOf` rewrites to ssh, or another credential store.

* `common/.gitconfig.d/00-default.conf` rewrites `git@github.com:` and `ssh://git@github.com/` (and the gist hosts) to https, so old clones and tools with ssh URLs keep working.
* It resets `credential.helper` with an empty value first, because the system gitconfig (Homebrew) sets `osxkeychain`, which would otherwise run before `gh` and could hand out another account's token. Then `credential."https://github.com".helper` is `!gh-git-credential`.
* `gh auth git-credential` serves only the active account: since gh 2.105 it reads `ActiveTokenWithRefresh` and hands back nothing when the request names another account. So the helper is the wrapper `common/bin/gh-git-credential`, stowed to `~/bin`: it asks `gh auth git-credential` first and, if that returns nothing, runs `gh auth token --user` for the account git asked for (and maps `gist.github.com` to `github.com`). `credential."https://github.com".username` selects that account: `suhlig` by default, overridden by the org files.
* Identity (name, e-mail, signing) and gh account follow the checkout location: `includeIf "gitdir:~/git/github.com/<org>/"` pulls in `common/.gitconfig.d/orgs/*.conf` (`nerab.conf`, `aishe.conf` for `nowak-reisen` and `speisehof`). There is no matching on remote URLs. Clones and worktrees therefore have to live below `~/git/<host>/<org>/`. The `includeIf` blocks come after `~/.gitconfig.local` on purpose, because git lets the later value win and an organisation's identity must beat a machine-wide default.
* `gh` itself also follows the checkout: the wrapper `common/bin/gh`, stowed to `~/bin/gh` (and therefore shadowing the Homebrew binary), sets `GH_TOKEN` from `credential."https://github.com".username` for the current repository. gh's API calls otherwise use the active keyring account, so a private organisation repository looks nonexistent while another account is active. `gh auth ...`, an explicit `GH_TOKEN`/`GH_HOST`/`GH_ENTERPRISE_TOKEN`, `--hostname`, and invocations outside a repository pass through untouched. If the configured account has no token (the work machine), the lookup fails and gh runs as before.

The tokens of Aishe (`aidrechs`) and nerab (`nerab`) never exist on the work machine. They are created on a personal machine with `gh auth login -h github.com -p https -w`, once per account, which adds them next to `suhlig`. This repo only ships the configuration; the tests only look at that.

`~/.gitconfig` is a machine-local untracked file (created by `bootstrap.zsh`) that includes `~/.gitconfig.d/00-default.conf` and allows machine-specific or enterprise tools (like CISO Vault Radar) to add global hooks without dirtying the dotfiles repository. `00-default.conf` includes `~/.gitconfig.local` (machine-local defaults, e.g. a work identity). `bootstrap.zsh` ensures `~/.gitconfig.d/orgs` exists as a real directory before stowing, so Stow does not fold it into a single symlink.

Do not place these files under `~/git/github.com/<org>/`: Stow would then own a directory that is also used for checkouts.

`git-signers` lists every key whose signatures should verify, including the work key from `dotfiles-ibm`. `user.useConfigOnly` is deliberately not set: the base config has a default name and e-mail, so it would have no effect.

## BenchUp CLI

`common/.config/zed/settings.json` runs the BenchUp MCP context server as `benchup bridge`, which edits the project open in BenchUp rather than a file on disk. The `benchup` command does not ship with the app: it is built from a checkout of `zerobuck3d/benchup` at `~/git/github.com/zerobuck3d/benchup` with `cargo install --locked --path crates/benchup-cli`, which puts it in `~/.cargo/bin`. It does not update itself, so pull that checkout and run the same command again to upgrade. The settings name the binary by absolute path, so `~/.cargo/bin` does not have to be on the `PATH` that Zed inherits.

The pairing token in `BENCHUP_AGENT_TOKEN` comes from BenchUp's Settings → Agent connection and stays a literal there because Zed does not expand variables in `context_servers`. That is acceptable: the bridge listens on `127.0.0.1` only and BenchUp connects out to it, so the token is of use only to programs already running on this machine, and Refresh token replaces it (the literal has to follow).

## Tests

`test/run` builds `test/debian/trixie/Dockerfile.slim`, whose last step runs `test/debian/trixie/verify.sh` (helpers in `test/lib.sh`, which `dotfiles-ibm` sources as well, so keep their names stable). When you change ssh or git config, add or adjust a check there; checks that guard a past bug say so in a comment. The image runs as the unprivileged user `tester`, not root, so permission problems show up. Run `shellcheck -x -P SCRIPTDIR test/lib.sh test/debian/trixie/verify.sh test/run` before committing.

Hooks are managed with pre-commit (`.pre-commit-config.yaml`, scripts in `.git-hooks/`); they are all `repo: local` on purpose. `pre-commit install --overwrite` installs the `pre-commit`, `pre-push` and `post-merge` types (`default_install_hook_types`). The `re-stow` hook has to stay in sync with `stow-dotfiles` in `bootstrap.zsh`.

