#!/bin/sh
# Checks the first apply on a new Linux machine that has neither SSH access to
# GitHub nor passwordless sudo: it must succeed, and a later apply must install
# what was missing. Runs in a throwaway Ubuntu container; needs docker:
#
#   tests/new-machine.sh
#
# GITHUB_TOKEN, when set, is passed on so mise is not rate limited.
# The inner scripts are single-quoted on purpose, and `A && pass || fail` is
# fine because pass cannot fail.
# shellcheck disable=SC2016,SC2015
set -eu

SRC=${DOTFILES_SRC:-$(cd "$(dirname "$0")/.." && pwd)}
IMAGE=${IMAGE:-ubuntu:26.04}

if [ "${1:-}" != inside ]; then
  exec docker run --rm -e GITHUB_TOKEN -v "$SRC:/src:ro" "$IMAGE" sh /src/tests/new-machine.sh inside
fi

if [ "$(id -u)" -eq 0 ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q
  # The prerequisites without rclone, fuse3 and ghostty, so that the apply has
  # something to install. openssh-client fails the clone as it would for real.
  apt-get install -y -q sudo curl git zsh zip unzip libatomic1 htop openssh-client expect
  useradd -m -s /usr/bin/zsh dev
  echo dev:dev-password | chpasswd
  usermod -aG sudo dev
  # A container has no systemd to hold the brain timer.
  for tool in loginctl systemctl; do
    printf '#!/bin/sh\necho "stand-in %s $*"\n' "$tool" >"/usr/local/bin/$tool"
    chmod +x "/usr/local/bin/$tool"
  done
  cp -R /src /home/dev/dotfiles
  rm -rf /home/dev/dotfiles/.git
  chown -R dev:dev /home/dev/dotfiles
  exec su dev -c "GITHUB_TOKEN='${GITHUB_TOKEN:-}' sh /home/dev/dotfiles/tests/new-machine.sh inside"
fi

failures=0
pass() { echo "ok   $*"; }
fail() { echo "FAIL $*" >&2; failures=$((failures + 1)); }
installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'ok installed'; }
cm() { zsh -c 'chezmoi "$@"' chezmoi "$@"; }

cd "$HOME"
git -C dotfiles init -q
curl -fsSL https://mise.run | sh

if out=$(.local/bin/mise x chezmoi@latest -- chezmoi init --apply --source "$HOME/dotfiles" </dev/null 2>&1); then
  pass "first apply ends with exit 0"
else
  fail "first apply exits $?"
fi
echo "$out"
case $out in *"install them with: sudo apt-get install -y rclone fuse3 ghostty"*) pass "says how to install the apt packages" ;; *) fail "no apt instructions" ;; esac
case $out in *"The brain (~/brain) is not cloned yet"*) pass "says how to get the brain" ;; *) fail "no brain instructions" ;; esac
installed rclone && fail "rclone installed without a password" || pass "rclone still missing"
[ ! -d brain ] && pass "brain still missing" || fail "brain exists"
pending=$(cm status)
case $pending in *apt-packages*) pass "apt step is pending" ;; *) fail "apt step not pending: $pending" ;; esac
case $pending in *brain-clone*) pass "brain clone is pending" ;; *) fail "brain clone not pending: $pending" ;; esac

# Now GitHub lets us in (a local repo stands in for the brain), and the apply
# runs in a terminal, where sudo asks for the password.
git init -q -b main "$HOME/stand-in"
echo '- a stand-in index entry' >stand-in/INDEX.md
git -C stand-in add INDEX.md
git -C stand-in -c user.name=test -c user.email=test@example.invalid commit -qm index
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="url.$HOME/stand-in.insteadOf"
export GIT_CONFIG_VALUE_0=git@github.com:rameskum/brain.git
if expect -c '
  set timeout 900
  spawn zsh -c "chezmoi apply"
  expect {
    -nocase "password:" { send "dev-password\r"; exp_continue }
    eof
  }
  exit [lindex [wait] 3]
'; then pass "second apply ends with exit 0"; else fail "second apply failed"; fi

for package in rclone fuse3 ghostty; do
  installed "$package" && pass "$package installed" || fail "$package still missing"
done
[ -d brain/.git ] && pass "brain cloned" || fail "brain not cloned"
[ "$(tail -n 1 .claude/CLAUDE.md)" = '- a stand-in index entry' ] &&
  pass "the same apply put the brain index into the agent instructions" || fail "agent instructions lack the brain index"
left=$(cm status)
[ -z "$left" ] && pass "chezmoi status is clean" || fail "chezmoi status: $left"

if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "all checks passed"
