#!/bin/sh
# chezmoi only asks before overwriting a target it has written itself, so a
# first apply would silently replace a machine's own files and directories.
# Before anything is written, move every existing target that is not already
# what chezmoi is about to write into ~/.dotfiles-backup/<timestamp>/.
#
# Not a template on purpose: run_once_ runs again when the content changes, and
# this content is the same on every machine and for every source change.
set -eu
umask 077 # the backup may hold tokens

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cm() {
  "$CHEZMOI_EXECUTABLE" --config "$CHEZMOI_CONFIG_FILE" --source "$CHEZMOI_WORKING_TREE" \
    --destination "$CHEZMOI_DEST_DIR" "$@"
}
# The target state as real files, directories and links under $work/expected.
# Its warnings are about the apply still in progress, so only show them on failure.
mkdir "$work/expected"
cm archive --format=tar --exclude=scripts,externals >"$work/expected.tar" 2>"$work/errors" || { cat "$work/errors" >&2; exit 1; }
tar -xmf "$work/expected.tar" -C "$work/expected" # -m: no "time in the future" noise
# find lists a directory before its contents. So a link standing where a
# directory belongs is moved first, and nothing behind it is ever touched.
find "$work/expected" -mindepth 1 >"$work/entries"

unchanged() { # expected, existing target
  # Archived links have mode 0000, which macOS enforces on readlink, so the
  # expected link target comes from chezmoi itself.
  if [ -L "$1" ]; then
    [ -L "$2" ] && [ "$(cm cat "$2")" = "$(readlink "$2")" ]
  elif [ -d "$1" ]; then
    [ -d "$2" ] && [ ! -L "$2" ]
  else
    [ -f "$2" ] && [ ! -L "$2" ] && cmp -s "$1" "$2"
  fi
}

backup=
while IFS= read -r expected; do
  path=${expected#"$work/expected/"}
  target=$CHEZMOI_DEST_DIR/$path
  [ -e "$target" ] || [ -L "$target" ] || continue
  unchanged "$expected" "$target" && continue
  if [ -z "$backup" ]; then
    backup=$CHEZMOI_DEST_DIR/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)
    mkdir -p "${backup%/*}"
    mkdir "$backup"
    echo "Moving existing files that these dotfiles replace into $backup"
  fi
  mkdir -p "$(dirname "$backup/$path")"
  mv "$target" "$backup/$path"
  echo "moved $target -> $backup/$path"
done <"$work/entries"
