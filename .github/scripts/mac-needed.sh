#!/bin/sh
# Reads changed paths, one per line, and prints `true` when any of them can
# affect the Mac check, else `false`. Only the paths listed here are known not
# to, so a new kind of file is checked on the Mac by default.
set -eu

needed=false
while IFS= read -r path || [ -n "$path" ]; do
  case $path in
    '') ;;
    # Documents and agent texts, copied or included as they are.
    README.md | AGENTS.md | home/AGENTS.md | chezmoi/private_dot_agents/skills/*.md) ;;
    # Linux only.
    chezmoi/private_dot_config/systemd/*) ;;
    chezmoi/private_dot_local/private_share/private_applications/*) ;;
    chezmoi/.chezmoiscripts/run_onchange_before_10-apt-packages.sh.tmpl | chezmoi/.chezmoidata/packages.yaml) ;;
    # Never runs in the Mac job.
    tests/no-secrets.sh | tests/no-secrets-selftest.sh | tests/ci-selftest.sh) ;;
    .github/dependabot.yml | .github/workflows/mac-retry.yml | .github/scripts/mac-retry.sh) ;;
    *)
      needed=true
      echo "can affect the Mac: $path" >&2
      ;;
  esac
done
echo "$needed"
