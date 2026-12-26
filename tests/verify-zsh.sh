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
if [ "$os_id" != macos ]; then
  same private_dot_local/private_share/private_applications/ghostty_ghostty.desktop .local/share/applications/ghostty_ghostty.desktop
  # The library path in that launcher is for Ghostty only; any other is kept.
  for value in /usr/lib/x86_64-linux-gnu /usr/lib/x86_64-linux-gnu: /opt/mine; do
    case $value in /opt/mine) expected=$value ;; *) expected="unset" ;; esac
    got=$(LD_LIBRARY_PATH=$value zsh -c 'print -r -- ${LD_LIBRARY_PATH-unset}')
    [ "$got" = "$expected" ] && pass "LD_LIBRARY_PATH=$value is $expected in zsh" || fail "LD_LIBRARY_PATH=$value is '$got' in zsh, expected $expected"
  done
fi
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
if mise_tools=$(zsh -i -c 'mise ls --current --no-header' 2>/dev/null </dev/null) && [ -n "$mise_tools" ]; then
  unwanted=$(printf '%s\n' "$mise_tools" | awk '$1 == "node" || $1 == "java" || $1 ~ /^npm:/ { print $1 }')
  [ -z "$unwanted" ] && pass "node, java and npm tools are not mise tools" || fail "still mise tools: $unwanted"
else
  fail "mise ls --current failed or lists nothing"
fi
same dot_nvm/default-packages .nvm/default-packages
# nvm_echo and __sdk_install exist only once the real manager is loaded.
check "nvm loads on first use, not at startup" '(( ! $+functions[nvm_echo] )) && nvm --version >/dev/null && (( $+functions[nvm_echo] )) && [[ $(nvm --version) == [0-9]* ]] && echo yes'
check "sdk loads on first use, not at startup" '(( ! $+functions[__sdk_install] )) && sdk version >/dev/null && (( $+functions[__sdk_install] )) && [[ $(sdk version) == *SDKMAN* ]] && echo yes'

# Installed versions are on PATH in interactive and non-interactive zsh without
# loading a manager, and a version chosen in a parent shell survives in child
# shells. Fake versions in a throwaway HOME, so nothing is downloaded.
fakehome=$(mktemp -d)
fake() { # path of a command, what it prints
  mkdir -p "$(dirname "$1")"
  printf '#!/bin/sh\necho %s\n' "$2" >"$1"
  chmod +x "$1"
}
for version in v98.1.0 v98.2.0 v99.1.0 v99.9.0 v99.10.0; do
  fake "$fakehome/.nvm/versions/node/$version/bin/node" "$version"
done
mkdir -p "$fakehome/.nvm/alias/lts" "$fakehome/.sdkman"
# As nvm writes them. The LTS release is newer than any installed Node of its
# line, as after `nvm ls-remote` has seen a new release.
echo lts/fake >"$fakehome/.nvm/alias/lts/*"
echo v98.3.0 >"$fakehome/.nvm/alias/lts/fake"
for part in "$HOME"/.sdkman/*; do
  [ "${part##*/}" = candidates ] || cp -R "$part" "$fakehome/.sdkman/"
done
java=$fakehome/.sdkman/candidates/java
for version in 98-fake 99-fake; do fake "$java/$version/bin/java" "$version"; done
ln -s 99-fake "$java/current"
for f in .zshenv .zshrc; do cp "$HOME/$f" "$fakehome/$f"; done

in_fakehome() { # description, expected last line, zsh arguments
  description=$1 expected=$2
  shift 2
  got=$(HOME=$fakehome ZDOTDIR=$fakehome zsh "$@" 2>/dev/null </dev/null | tail -n 1)
  [ "$got" = "$expected" ] && pass "$description" || fail "$description: got '$got', expected '$expected'"
}
for mode in -c -ic; do
  for default in 99 node; do
    echo "$default" >"$fakehome/.nvm/alias/default"
    in_fakehome "nvm default '$default' is the newest match (zsh $mode)" v99.10.0 "$mode" 'node -v'
  done
  # From /bin/sh, which does not see the node function of ~/.zshrc.
  for default in 'lts/*' lts/fake; do
    echo "$default" >"$fakehome/.nvm/alias/default"
    in_fakehome "nvm default '$default' is the newest installed Node of that line (zsh $mode)" v98.2.0 "$mode" '/bin/sh -c "node -v"'
  done
  echo node >"$fakehome/.nvm/alias/default"
  in_fakehome "current SDKMAN java is on PATH (zsh $mode)" "99-fake $java/current" "$mode" 'print -r -- $(java) $JAVA_HOME'
  in_fakehome "Node chosen in the parent shell is kept (zsh $mode)" v99.1.0 \
    -c "NVM_BIN=\$NVM_DIR/versions/node/v99.1.0/bin zsh $mode 'node -v'"
  in_fakehome "java chosen with sdk use is kept in a child (zsh $mode)" "98-fake $java/98-fake" \
    -ic "sdk use java 98-fake >/dev/null; zsh $mode 'print -r -- \$(java) \$JAVA_HOME'"
done
in_fakehome ".zshenv is complete in a script with nounset and errexit" "v99.10.0 99-fake $java/current nano" \
  -c 'unset NVM_BIN JAVA_HOME EDITOR; zsh -euc "print -r -- \$(node -v) \$(java) \$JAVA_HOME \$EDITOR"'
in_fakehome "loading sdk keeps the java chosen in the parent shell" "98-fake $java/98-fake" \
  -ic 'sdk use java 98-fake >/dev/null; zsh -ic "sdk version >/dev/null; print -r -- \$(java) \$JAVA_HOME"'
rm -rf "$fakehome"

if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "all checks passed"
