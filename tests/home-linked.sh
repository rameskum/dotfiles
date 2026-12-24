#!/bin/sh
# Every file under home/ is used: chezmoi links it, or renders it. A file is
# used when chezmoi's source names it, or names one of its parent directories
# (a symlink_ entry links the whole directory).
#
#   tests/home-linked.sh
#
# DOTFILES_SRC is the chezmoi source checkout (default: this repo).
set -eu

SRC=${DOTFILES_SRC:-$(cd "$(dirname "$0")/.." && pwd)}
failures=0

# True when chezmoi/ names $1 as a whole path: the value of a symlink_ template
# or a joinPath argument.
named() {
  re=$(printf '%s' "$1" | sed 's/[.[\*^$]/\\&/g')
  grep -rEq "(^|[/\"])home/$re(\"|\$)" "$SRC/chezmoi"
}

# Checks the file itself, then each parent directory down to home/.
used() {
  path=$1
  named "$path" && return 0
  while [ "${path#*/}" != "$path" ]; do
    path=${path%/*}
    named "$path" && return 0
  done
  return 1
}

cd "$SRC/home"
for file in $(find . -type f | sed 's|^\./||' | sort); do
  if used "$file"; then
    echo "ok   home/$file is linked or rendered"
  else
    echo "FAIL home/$file is not linked or rendered by chezmoi" >&2
    failures=$((failures + 1))
  fi
done

[ "$failures" -eq 0 ]
