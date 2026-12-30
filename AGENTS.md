# Project notes for agents

Deliberate decisions - do NOT silently revert them.

chezmoi setup (`chezmoi/`, Linux and macOS):

- mise is the source of CLI tools and runtimes (`chezmoi/private_dot_config/mise/config.toml.tmpl`), on both OSes, except Node (nvm, pinned in `chezmoi/.chezmoiexternal.toml`, global npm CLIs in `chezmoi/dot_nvm/default-packages`) and Java (SDKMAN); there is no Homebrew. A tool off that list is removed (`mise prune`), so declare every tool there.
- apt installs only `chezmoi/.chezmoidata/packages.yaml` (Linux prerequisites, `htop`, `rclone`, `fuse3`, and `ghostty` where the release has it). zsh plugins are chezmoi externals. GUI apps (Bitwarden, and Ghostty on macOS) are installed by hand.
- Files under `home/` are linked with chezmoi `symlink_` entries, not copied, because apps rewrite them (pi settings, lazy.nvim, herdr runtime files). The exception is `home/AGENTS.md`, which is rendered together with `~/brain/INDEX.md`.
- `~/brain` (private `rameskum/brain`) is cloned by a script, not a chezmoi external: its own `bin/brain-sync` pulls it every 15 minutes (systemd user timer, launchd agent). `DOTFILES_SKIP_BRAIN=1` skips both.
- Windows is out of scope.
