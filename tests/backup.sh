#!/bin/sh
# Checks that the first apply keeps what was already there: everything chezmoi
# is about to replace is moved to ~/.dotfiles-backup/<timestamp>/ first.
# Works only in throwaway homes of its own; needs chezmoi on PATH:
#
#   mise x chezmoi@latest -- tests/backup.sh
#
# `A && pass || fail` is fine because pass cannot fail.
# shellcheck disable=SC2015
set -eu

SRC=${DOTFILES_SRC:-$(cd "$(dirname "$0")/.." && pwd)}
CHEZMOI=$(command -v chezmoi) || { echo "FAIL chezmoi not found" >&2; exit 1; }
failures=0

pass() { echo "ok   $*"; }
fail() { echo "FAIL $*" >&2; failures=$((failures + 1)); }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
work=$(cd "$work" && pwd -P)

# chezmoi with everything it reads and writes inside $home. Externals are
# network downloads that never replace a file, so they are left out.
cm() {
  HOME=$home XDG_CONFIG_HOME=$home/.config XDG_DATA_HOME=$home/.local/share \
    XDG_CACHE_HOME=$home/.cache XDG_STATE_HOME=$home/.local/state \
    DOTFILES_SKIP_INSTALL=1 "$CHEZMOI" "$@"
}
# ~/.nvm stands in for the nvm archive (an external): chezmoi cannot write
# ~/.nvm/default-packages into a directory the excluded external would create.
first_apply() {
  mkdir -p "$home/.nvm"
  cm init --apply --no-tty --exclude=externals --source "$SRC" 2>&1
}

backups() { find "$home/.dotfiles-backup" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l | tr -d ' '; }

# A machine with its own config.
home=$work/used
originals=$work/originals
seed() { # path under $HOME
  mkdir -p "$(dirname "$home/$1")" "$(dirname "$originals/$1")"
  echo "my own $1" >"$home/$1"
  cp "$home/$1" "$originals/$1"
}
seed .config/nvim/init.lua
seed .config/herdr/session.json
seed .pi/agent/extensions/mine.js
seed .pi/agent/settings.json
seed .claude/CLAUDE.md
seed ".zshrc"
# The retired Ghostty snap launcher, which .chezmoiremove takes away on Linux.
launcher=.local/share/applications/ghostty_ghostty.desktop
mkdir -p "$home/${launcher%/*}"
echo "old launcher" >"$home/$launcher"
# Left alone: already identical, already the expected link, or not managed.
mkdir -p "$home/.config/ghostty" "$home/.config/opencode"
cp "$SRC/chezmoi/private_dot_config/starship.toml" "$home/.config/starship.toml"
ln -s "$SRC/home/.config/opencode/opencode.jsonc" "$home/.config/opencode/opencode.jsonc"
echo "not managed" >"$home/.config/ghostty/mine.conf"
# A link where chezmoi wants a directory: the link itself is replaced, so it is
# backed up, and nothing behind it is touched.
mkdir -p "$work/elsewhere"
echo "behind a link" >"$work/elsewhere/.skill-lock.json"
ln -s "$work/elsewhere" "$home/.agents"

if out=$(first_apply); then pass "first apply succeeds"; else fail "first apply: $out"; fi
[ "$(backups)" = 1 ] && pass "one backup directory" || fail "expected one backup directory, got $(backups)"
backup=$(find "$home/.dotfiles-backup" -mindepth 1 -maxdepth 1 2>/dev/null | head -n 1)

for file in .config/nvim/init.lua .config/herdr/session.json .pi/agent/extensions/mine.js \
  .pi/agent/settings.json .claude/CLAUDE.md .zshrc; do
  cmp -s "$originals/$file" "$backup/$file" && pass "$file kept in the backup" || fail "$file lost"
done
for path in .config/nvim .config/herdr .pi/agent/extensions .pi/agent/settings.json .claude/CLAUDE.md .zshrc .agents; do
  case $out in
    *"$home/$path ->"*) pass "reports moving $path" ;;
    *) fail "does not report moving $path" ;;
  esac
done
[ -L "$home/.config/nvim" ] && [ "$(readlink "$home/.config/nvim")" = "$SRC/home/.config/nvim" ] \
  && pass ".config/nvim is now the managed link" || fail ".config/nvim is not the managed link"

if [ "$(uname -s)" = Linux ]; then
  [ ! -e "$home/$launcher" ] && pass "old Ghostty launcher removed" || fail "old Ghostty launcher still there"
fi

for path in .config/starship.toml .config/opencode/opencode.jsonc .config/ghostty/mine.conf; do
  [ ! -e "$backup/$path" ] && [ ! -L "$backup/$path" ] && [ -e "$home/$path" ] \
    && pass "$path left in place" || fail "$path was moved"
done
[ -L "$backup/.agents" ] && [ "$(readlink "$backup/.agents")" = "$work/elsewhere" ] \
  && pass "link in place of a directory kept in the backup" || fail ".agents link lost"
[ "$(cat "$work/elsewhere/.skill-lock.json" 2>/dev/null)" = "behind a link" ] \
  && pass "nothing behind that link was touched" || fail "file behind the .agents link changed"
[ -n "$(find "$home/.dotfiles-backup" -prune -perm 700)" ] \
  && pass "backup is private" || fail "backup is not 0700"

# Applying again has nothing left to move.
if out=$(cm apply --no-tty --exclude=externals 2>&1); then pass "second apply succeeds"; else fail "second apply: $out"; fi
[ "$(backups)" = 1 ] && pass "second apply creates no backup" || fail "second apply changed the backups: $(backups)"
diff=$(cm diff --no-pager --exclude=externals 2>&1) || true
[ -z "$diff" ] && pass "chezmoi diff is empty" || fail "chezmoi diff is not empty: $diff"

# A machine with nothing on it gets no backup directory.
home=$work/clean
mkdir -p "$home/brain"
index_line='- machines/test-host.md - a seeded index entry'
printf '%s\n' "$index_line" >"$home/brain/INDEX.md"
if out=$(first_apply); then pass "clean-home apply succeeds"; else fail "clean-home apply: $out"; fi
[ ! -e "$home/.dotfiles-backup" ] && pass "clean home gets no backup directory" || fail "clean home got a backup directory"

# The brain index in ~/brain/INDEX.md ends every agent instruction file, after
# the shared instructions from home/AGENTS.md.
shared_last=$(sed '/./!d' "$SRC/home/AGENTS.md" | tail -n 1)
for file in .claude/CLAUDE.md .codex/AGENTS.md .config/opencode/AGENTS.md; do
  [ "$(tail -n 1 "$home/$file" 2>/dev/null)" = "$index_line" ] \
    && pass "$file ends with the brain index" || fail "$file does not end with the brain index"
  grep -qxF "$shared_last" "$home/$file" 2>/dev/null \
    && pass "$file carries home/AGENTS.md before the index" || fail "$file lacks home/AGENTS.md"
done

if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "all checks passed"
