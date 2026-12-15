#!/bin/sh
# Checks an applied setup (Linux, macOS). Run it after `chezmoi init --apply`,
# with HOME pointing at the applied home:
#
#   HOME=/tmp/home tests/verify-zsh.sh
#
# DOTFILES_SRC is the chezmoi source checkout (default: this repo).
# The zsh snippets are single-quoted on purpose (zsh expands them, not sh), and
# `A && pass || fail` is fine because pass cannot fail.
# shellcheck disable=SC2016,SC2015,SC1091
set -eu

SRC=${DOTFILES_SRC:-$(cd "$(dirname "$0")/.." && pwd)}
TAB=$(printf '\t')
failures=0

pass() { echo "ok   $*"; }
fail() { echo "FAIL $*" >&2; failures=$((failures + 1)); }

# Runs one zsh snippet in an interactive shell that loads ~/.zshrc.
zsh_i() { zsh -i -c "$1" 2>&1; }

[ -f "$HOME/.zshrc" ] || { echo "FAIL $HOME/.zshrc missing" >&2; exit 1; }

# chezmoi comes from mise, which a plain sh does not have on PATH; zsh does,
# through ~/.zshenv.
CHEZMOI=$(command -v chezmoi || zsh -c 'command -v chezmoi' || true)
[ -n "$CHEZMOI" ] || { echo "FAIL chezmoi not found" >&2; exit 1; }

# The OS logo the shared starship.toml puts in the prompt. The os module is off
# in starship's defaults, so this glyph proves the config took effect. Other
# Linux distributions show starship's own symbol, so there the prompt
# character stands in for it.
os_id=$( [ "$(uname -s)" = Darwin ] && echo macos || (. /etc/os-release && echo "$ID") )
case $os_id in
  macos) os_symbol=$(printf '\357\205\271') ;;  # U+F179
  ubuntu) os_symbol=$(printf '\357\214\233') ;; # U+F31B
  debian) os_symbol=$(printf '\357\214\206') ;; # U+F306
  *)
    os_symbol=$(printf '\342\235\257') # U+276F, the prompt character
    echo "skip OS logo check (no starship.toml symbol for $os_id)"
    ;;
esac

# Files: same bytes as the source.
same() { # source path under chezmoi/, target path under $HOME
  cmp -s "$SRC/chezmoi/$1" "$HOME/$2" && pass "$2 matches source" || fail "$2 differs from source"
}
same private_dot_config/starship.toml .config/starship.toml
same private_dot_config/ghostty/config.ghostty .config/ghostty/config.ghostty
same private_dot_config/git/config .config/git/config
same private_dot_ssh/private_config .ssh/config
same private_dot_ssh/private_github.pub .ssh/github.pub
# ssh refuses a config that others can write.
[ -z "$(find "$HOME/.ssh/config" \( -perm -020 -o -perm -002 \) -print)" ] \
  && pass ".ssh/config is not group or world writable" || fail ".ssh/config is group or world writable"
# Directories that hold tokens and app state stay private to the user.
for dir in .config .local .local/share .claude .codex .pi .pi/agent .agents; do
  [ -n "$(find "$HOME/$dir" -prune -perm 700)" ] \
    && pass "$dir is 0700" || fail "$dir is not 0700"
done
[ -f "$HOME/.agents/.skill-lock.json" ] && pass "skill lockfile present" || fail "skill lockfile missing"
for skill in "$SRC"/chezmoi/private_dot_agents/skills/*/SKILL.md; do
  name=$(basename "$(dirname "$skill")")
  cmp -s "$skill" "$HOME/.agents/skills/$name/SKILL.md" \
    && pass "own skill $name installed" || fail "own skill $name missing or differs from source"
  [ -f "$HOME/.claude/skills/$name/SKILL.md" ] \
    && pass "own skill $name linked for Claude" || fail "own skill $name not linked into ~/.claude/skills"
done

# The agent instruction files are rendered copies that carry home/AGENTS.md.
for file in .claude/CLAUDE.md .codex/AGENTS.md .config/opencode/AGENTS.md; do
  [ ! -L "$HOME/$file" ] && grep -qF 'Read the brain file before acting on its topic.' "$HOME/$file" \
    && pass "$file carries the shared instructions" || fail "$file lacks the shared instructions"
done

# Every symlink chezmoi manages resolves (the edit-in-place files under home/).
links=$("$CHEZMOI" --source "$SRC" managed --include=symlinks --path-style=absolute)
[ -n "$links" ] || fail "no managed symlinks"
for link in $links; do
  [ -e "$link" ] && pass "symlink ${link#"$HOME"/} resolves" || fail "symlink ${link#"$HOME"/} is dangling"
done

# A real interactive session in a pseudo-terminal: clean startup, the prompt is
# drawn, Tab completes, an earlier command comes back as a suggestion.
python3 "$SRC/tests/shell-pty.py" "$os_symbol" || failures=$((failures + 1))

# Aliases: every alias that applies here (and whose command exists) is defined
# with the command from aliases.yaml. Rendered first so a chezmoi failure fails
# the check instead of feeding the loop an empty list.
if ! aliases=$("$CHEZMOI" --source "$SRC" execute-template <"$SRC/tests/aliases.tmpl") || [ -z "$aliases" ]; then
  fail "could not render the alias list with chezmoi"
fi
# The value comes from stdout only: a non-tty interactive zsh always prints
# warnings on stderr, which must not count as an alias. `requires` is last
# because read collapses an empty tab-separated field in the middle.
while IFS=$TAB read -r name command requires; do
  [ -n "$name" ] || continue
  if [ -n "$requires" ] && ! zsh_i "(( \$+commands[$requires] ))" >/dev/null; then
    echo "skip alias $name ($requires not installed)"
    continue
  fi
  actual=$(zsh -i -c 'print -r -- ${aliases[$1]-UNDEFINED}' zsh "$name" 2>/dev/null </dev/null | tail -n 1)
  if [ "$actual" = "$command" ]; then
    pass "alias $name"
  elif [ "$actual" = UNDEFINED ]; then
    fail "alias $name not defined"
  else
    fail "alias $name is '$actual', expected '$command'"
  fi
done <<EOF_ALIASES
$aliases
EOF_ALIASES

# Completion, suggestions, highlighting, fzf, zoxide, prompt.
check() { # description, zsh snippet that must print "yes"
  if [ "$(zsh_i "$2" | tail -n 1)" = yes ]; then pass "$1"; else fail "$1"; fi
}
check "completion loaded (compinit)" '(( $+functions[compdef] )) && echo yes'
check "case-insensitive completion matcher" 'zstyle -s :completion: matcher-list m && [[ $m == *a-zA-Z* ]] && echo yes'
if zsh_i '(( $+commands[starship] ))' >/dev/null; then
  prompt=$(zsh_i "cd '$SRC' && STARSHIP_SHELL=zsh starship prompt")
  case $prompt in *"$os_symbol"*) pass "starship prompt uses starship.toml" ;; *) fail "starship prompt is missing $os_symbol: $prompt" ;; esac
else
  fail "starship not installed"
fi
check "autosuggestions loaded" '(( $+functions[_zsh_autosuggest_start] )) && echo yes'
check "syntax highlighting loaded" '(( ${+ZSH_HIGHLIGHT_VERSION} )) && echo yes'
check "history substring search loaded" '(( $+functions[history-substring-search-up] )) && echo yes'
check "Ctrl+F accepts the suggestion" '[[ $(bindkey "^f") == *autosuggest-accept ]] && echo yes'
check "fzf Ctrl+R widget" '[[ $(bindkey "^r") == *fzf-history-widget ]] && echo yes'
check "zoxide z command" '(( $+functions[z] )) && echo yes'

# mise: every tool in the config is installed and wins on PATH, in interactive
# shells (mise activate) and non-interactive ones (shims, via ~/.zshenv).
missing=$(zsh -i -c 'mise ls --current --missing --no-header' 2>/dev/null)
[ -z "$missing" ] && pass "mise: every configured tool is installed" || fail "mise: missing tools: $missing"
for tool in chezmoi starship fzf zoxide rg fd jq bat nvim lazygit gh uv bun; do
  where=$(zsh_i "whence -p $tool" | tail -n 1)
  case $where in */mise/*) pass "$tool from mise" ;; *) fail "$tool not from mise: ${where:-not found}" ;; esac
done
where=$(zsh -c 'whence -p starship' 2>&1 || true)
case $where in */mise/*) pass "non-interactive zsh finds mise tools" ;; *) fail "non-interactive zsh: starship ${where:-not found}" ;; esac

# Node and Java are not mise tools: nvm and SDKMAN manage them, and load on
# first use. The versions are installed by hand, so only the managers are checked.
for tool in node java; do
  if grep -Eq "^[\"']?(npm:)?${tool}[\"']?[[:space:]]*=" "$HOME/.config/mise/config.toml" \
    || zsh -i -c 'mise ls --current --no-header' 2>/dev/null | grep -Eq "^${tool}[[:space:]]"; then
    fail "$tool is still a mise tool"
  else
    pass "$tool is not a mise tool"
  fi
done
if grep -Eq '^"?npm:' "$HOME/.config/mise/config.toml"; then fail "mise still lists npm tools"; else pass "mise lists no npm tools"; fi
same dot_nvm/default-packages .nvm/default-packages
check "nvm loads on first use" '[[ $(whence -w nvm) == *function* ]] && [[ $(nvm --version) == [0-9]* ]] && echo yes'
check "sdk loads on first use" '[[ $(whence -w sdk) == *function* ]] && sdk version | grep -q SDKMAN && echo yes'
check "nvm and SDKMAN are lazy, not loaded at startup" '(( ! $+functions[nvm_use] && ! $+functions[__sdkman_auto_answer] )) && echo yes'
# A default Node (as `nvm install` leaves it) is on PATH in interactive and
# non-interactive zsh without loading nvm. Uses a fake version in a throwaway
# NVM_DIR copy of the layout, so no Node is downloaded.
fake=$(mktemp -d)
mkdir -p "$fake/versions/node/v99.1.0/bin" "$fake/alias"
printf '#!/bin/sh\necho v99.1.0\n' >"$fake/versions/node/v99.1.0/bin/node"
chmod +x "$fake/versions/node/v99.1.0/bin/node"
echo 99 >"$fake/alias/default"
# NVM_DIR is set by ~/.zshenv, so the layout is linked under the real path in a copy of HOME.
fakehome=$(mktemp -d)
ln -s "$fake" "$fakehome/.nvm"
for f in .zshenv .zshrc; do cp "$HOME/$f" "$fakehome/$f"; done
for mode in "-c" "-i -c"; do
  # shellcheck disable=SC2086
  got=$(HOME=$fakehome ZDOTDIR=$fakehome zsh $mode 'node -v' 2>/dev/null </dev/null | tail -n 1)
  [ "$got" = v99.1.0 ] && pass "default nvm Node is on PATH (zsh $mode)" || fail "default nvm Node not on PATH (zsh $mode): '$got'"
done
rm -rf "$fake" "$fakehome"

if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "all checks passed"
