# Project notes for agents

Deliberate decisions - do NOT silently revert them.

chezmoi setup (`chezmoi/`, Linux and macOS):

- mise is the only source of CLI tools and runtimes (`chezmoi/private_dot_config/mise/config.toml.tmpl`), on both OSes; there is no Homebrew. A tool off that list is removed (`mise prune`), so declare every tool there.
- apt installs only `chezmoi/.chezmoidata/packages.yaml` (Linux prerequisites and `htop`). zsh plugins are chezmoi externals. GUI apps (Ghostty, Bitwarden) are installed by hand.
- Files under `home/` are linked with chezmoi `symlink_` entries, not copied, because apps rewrite them (pi settings, lazy.nvim, herdr runtime files).
- Windows is out of scope.

Legacy Nix/home-manager setup (until this machine has moved to chezmoi):

- `homebrew.cleanup = true` in `home.nix` is intentional: every Homebrew formula must be declared, and ad-hoc `brew install`s are removed on rebuild.
- Software comes only from Nix (`home.packages`) or Homebrew formulae. Apps that can't (Brave, 1Password, ...) are installed by hand; don't add apt/system layers for them.
- The only apt packages it installs are the prerequisites in `bootstrap.sh`.
- The repo can be cloned anywhere; `~/.dotfiles` is a symlink to the clone and all `mkOutOfStoreSymlink` paths go through it.
