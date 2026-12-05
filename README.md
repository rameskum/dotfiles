# dotfiles

My shell, prompt, tools, runtimes and agent config, the same on Linux and macOS, applied with [chezmoi](https://www.chezmoi.io).
Every CLI tool and language runtime comes from [mise](https://mise.jdx.dev), so neither OS needs Homebrew.

## What you get

| | Linux | macOS |
| --- | --- | --- |
| Shell | zsh: `~/.zshenv` (PATH and environment for every zsh) and `~/.zshrc` | same |
| Prompt | starship, `~/.config/starship.toml` | same |
| Aliases | one list, rendered into `~/.zshrc` | same |
| Suggestions, highlighting, history search | zsh plugins cloned by chezmoi into `~/.local/share/zsh/plugins` | same |
| Completion | `compinit`, case-insensitive menu | same |
| fzf, zoxide | `Ctrl+R`, `Ctrl+T`, `z` | same |
| CLI tools and runtimes | mise, `~/.config/mise/config.toml` | same, without eza |
| Terminal | Ghostty, `~/.config/ghostty/config.ghostty` (it bundles JetBrains Mono and the Nerd Font symbols) | same |
| git, ssh | `~/.config/git/config`; `~/.ssh/config` with the Bitwarden SSH agent | same |
| Agent config | `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, opencode, pi, herdr, Neovim: symlinks into `home/` in this repo | same |
| Agent skills | `~/.agents/.skill-lock.json`, my own skills, linked into `~/.claude/skills` | same |

mise installs, from `chezmoi/private_dot_config/mise/config.toml`: chezmoi, starship, fzf, zoxide, ripgrep, fd, jq, bat, eza (Linux), Neovim, lazygit, gh, uv, opencode; node, Java and bun; and my global npm CLIs (the `*-axi` tools, acpx, backpass, clerk, gnhf, pyright, TypeScript and its language server).
On Linux, apt installs the few packages listed in `chezmoi/.chezmoidata/packages.yaml` (`curl git zsh htop`).
Nothing else is installed.

## New machine

The first apply replaces these paths if the machine already has them, directories with everything in them:

- `~/.zshenv`, `~/.zshrc`
- `~/.config/{nvim,herdr}` (whole directories become links), `~/.config/{starship.toml,ghostty/config.ghostty,git/config,mise/config.toml}`, `~/.config/opencode/{AGENTS.md,opencode.jsonc}`
- `~/.ssh/{config,github.pub}`
- `~/.claude/CLAUDE.md`, `~/.claude/skills/{babysit,goodnight}`, `~/.codex/AGENTS.md`
- `~/.pi/agent/{extensions,themes}` (whole directories become links), `~/.pi/agent/{models.json,settings.json}`
- `~/.agents/.skill-lock.json`, `~/.agents/skills/{babysit,goodnight}/SKILL.md`

Before writing anything, it moves each one that differs from what it is about to write into `~/.dotfiles-backup/<timestamp>/`, under the same relative path, and prints what it moved.
A link or file standing where one of their parent directories belongs (a symlinked `~/.config`, say) is moved there too.
Copy back anything you want to keep: put it into the repo, or into the new file or directory.

This happens once (a machine that applied this setup before the backup existed gets it on its next apply).
Applying selected files only (`chezmoi apply <path>`) makes no backup.

### Linux (Ubuntu, Debian)

1. Prerequisites (Debian has no `sudo` by default; install it as root first):

   ```sh
   sudo apt-get install -y curl git zsh htop
   ```

2. Install mise, then apply with chezmoi run through mise:

   ```sh
   curl -fsSL https://mise.run | sh
   ~/.local/bin/mise x chezmoi@latest -- chezmoi init --apply rameskum/dotfiles
   ```

3. Make zsh the login shell: `chsh -s "$(command -v zsh)"`, then log out and in.
4. Install by hand: Ghostty (`sudo snap install ghostty --classic`) and Bitwarden (turn its SSH agent on).

### macOS

1. Install Ghostty from <https://ghostty.org> (the official `.dmg`, it updates itself).
2. Install mise, then apply with chezmoi run through mise:

   ```sh
   curl -fsSL https://mise.run | sh
   ~/.local/bin/mise x chezmoi@latest -- chezmoi init --apply rameskum/dotfiles
   ```

3. Install Bitwarden by hand and turn its SSH agent on.

zsh is already the login shell. eza is not installed on macOS, because it publishes no macOS binary, so `ls` stays plain.

## Daily use

chezmoi copies most files. Edit the source, then apply:

```sh
chezmoi edit --apply ~/.zshrc                # edit the source copy and apply it
chezmoi cd                                   # shell in the clone, to edit anything else, commit and push
chezmoi update                               # on another machine: pull and apply
chezmoi diff                                 # what an apply would change
```

- `.zshrc`, `.zshenv` and the mise config are templates. `chezmoi re-add` skips templates, so always change them with `chezmoi edit`.
- Plain files (`~/.config/starship.toml`, `~/.config/ghostty/config.ghostty`, `~/.agents/.skill-lock.json`) can also be edited in place and pulled back with `chezmoi re-add <file>`.
- The files under `home/` are not copied: chezmoi links `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.config/opencode/{AGENTS.md,opencode.jsonc}`, `~/.config/nvim`, `~/.config/herdr` and `~/.pi/agent/{themes,extensions,models.json,settings.json}` straight to them. Editing either side edits the repo, and apps that rewrite their own files (pi, lazy.nvim) keep working.
- To use a clone somewhere else (for example `~/github/rameskum/dotfiles`), run `chezmoi init --source <that clone>` once. Later runs keep using it.

### Aliases

The alias list is `chezmoi/.chezmoidata/aliases.yaml`, defined once.
An entry can have `requires: <command>` (only define it when that command exists) and `os: [linux]` (only on those OSes).

After editing the list: `chezmoi apply`.

### Tools and runtimes

Edit `chezmoi/private_dot_config/mise/config.toml.tmpl` (`chezmoi edit ~/.config/mise/config.toml`) and `chezmoi apply`.
chezmoi then runs `mise install` and `mise prune`, so a tool taken off the list is removed.
Update everything with `mise upgrade`.

### Agent skills

- `~/.agents/.skill-lock.json` is tracked: after installing or updating skills, run `chezmoi re-add ~/.agents/.skill-lock.json`.
- Third-party skills are not stored here. `npx -y skills update -g -y` reinstalls every skill in the lockfile into `~/.agents/skills` and links each into `~/.claude/skills`. It installs the latest version of each skill and records the commit it got, so the lockfile changes; `chezmoi re-add` it afterwards.
- My own skills go in `chezmoi/private_dot_agents/skills/<name>/SKILL.md`, plus a `chezmoi/private_dot_claude/skills/symlink_<name>` link so Claude Code sees them. `chezmoi apply` copies them to `~/.agents/skills/`.
- My own skills:
  - `goodnight` (run `/goodnight [focus]` from a Firstmate home before bed for an overnight review, issue and fix run across my 3 most recently pushed repos, with a Lavish morning report).
  - `babysit` (type `babysit [instructions] [until <time>]` to a Firstmate home to let it keep the backlog moving and merge routine PRs for me until I type `stop`; anything risky or critical waits for me, and `stop` renders a short Lavish report).

### Switches

Set these in the environment of the first `chezmoi init`:

| Variable | Effect |
| --- | --- |
| `DOTFILES_SKIP_INSTALL=1` | Do not run the install scripts (apt, mise). |

It is stored in `~/.config/chezmoi/chezmoi.toml`; re-run `chezmoi init` to change it.

### Try a change without touching your home

```sh
home=$(mktemp -d)
HOME=$home DOTFILES_SKIP_INSTALL=1 ~/.local/bin/mise x chezmoi@latest -- chezmoi init --apply --no-tty --source "$PWD"
```

## What stays manual

- The prerequisites above: apt packages on Linux, mise, `chsh` to zsh.
- GUI apps: Ghostty (snap on Linux, `.dmg` on macOS), Bitwarden, anything else.
- Secrets. Nothing secret is in this repo and nothing is rendered into a file:
  - SSH keys live in the Bitwarden desktop SSH agent. `~/.ssh/config` points ssh at `~/.bitwarden-ssh-agent.sock` when that socket exists (otherwise the agent in `SSH_AUTH_SOCK` is used) and pins `github.com` to `~/.ssh/github.pub` (a public key).
  - Infisical is used at runtime: install the CLI and log in. `~/.zshenv` exports `INFISICAL_DOMAIN`.
- Third-party agent skills (reinstall from the lockfile).

## Checking it works

CI (`.github/workflows/chezmoi.yml`) runs the new-machine path from the checkout on `ubuntu-latest` and `macos-latest`: mise, then `chezmoi init --apply` through mise, into a fresh home. It then runs `tests/ssh-agent.sh` (the ssh config uses the Bitwarden agent only when its socket exists, and an agent in `SSH_AUTH_SOCK` works without it) and `tests/verify-zsh.sh`, checks that a second apply changes nothing, and runs `tests/backup.sh` (a first apply over existing files backs them up; a clean home gets no backup). `verify-zsh.sh` checks:

- starship.toml, the Ghostty config, git config, ssh config and `github.pub` are byte-identical to the source;
- the skill lockfile and my own skills are installed, and each own skill is linked into `~/.claude/skills`;
- every symlink chezmoi manages resolves;
- a real interactive zsh session in a pseudo-terminal (`tests/shell-pty.py`) draws the prompt with this OS's logo, completes a path with Tab and offers an earlier command as a suggestion;
- every alias that applies here is defined with the command from `aliases.yaml`; completion, autosuggestions, syntax highlighting, history substring search, fzf and zoxide are loaded;
- every mise tool is installed and comes first on PATH, in interactive and non-interactive zsh, and `JAVA_HOME` comes from mise.

To run the same checks on a machine where you applied the setup: `tests/verify-zsh.sh`.

## Repo tour

- `.chezmoiroot` - points chezmoi at the `chezmoi/` directory.
- `chezmoi/` - the chezmoi source state:
  - `dot_zshenv.tmpl`, `dot_zshrc.tmpl` - the shell config.
  - `private_dot_config/starship.toml`, `private_dot_config/ghostty/` - the prompt and terminal config.
  - `private_dot_config/mise/config.toml.tmpl` - every CLI tool and runtime.
  - `private_dot_config/git/`, `private_dot_ssh/` - git identity, ssh config and the GitHub public key.
  - `private_dot_claude/`, `private_dot_codex/`, `private_dot_config/opencode/`, `private_dot_config/symlink_*`, `private_dot_pi/` - the links into `home/`.
  - `private_dot_agents/` - the skill lockfile and my own skills.
  - `private_dot_local/private_share/.chezmoiexternal.toml` - the zsh plugins.
  - `.chezmoidata/` - aliases, environment variables and the apt list.
  - `.chezmoiscripts/` - the first-apply backup, and the apt (Linux) and mise install scripts.
  - `.chezmoi.toml.tmpl` - init-time settings.
- `home/` - files that are linked, not copied (agent instructions, Neovim, herdr, pi, opencode).
- `tests/` - the checks CI runs: `verify-zsh.sh`, `shell-pty.py` (interactive session), `backup.sh`, `no-secrets.sh` (all tracked files) and its `no-secrets-selftest.sh`.
- `.github/workflows/chezmoi.yml` - the CI workflow.
