# Project notes for agents

Deliberate decisions - do NOT silently revert them.

chezmoi setup (`chezmoi/`, Linux and macOS):

- mise is the only source of CLI tools and runtimes (`chezmoi/private_dot_config/mise/config.toml.tmpl`), on both OSes; there is no Homebrew. A tool off that list is removed (`mise prune`), so declare every tool there.
- apt installs only `chezmoi/.chezmoidata/packages.yaml` (Linux prerequisites and `htop`). zsh plugins are chezmoi externals. GUI apps (Ghostty, Bitwarden) are installed by hand.
- Files under `home/` are linked with chezmoi `symlink_` entries, not copied, because apps rewrite them (pi settings, lazy.nvim, herdr runtime files).
- Windows is out of scope.
