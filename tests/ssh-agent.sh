#!/bin/sh
# Checks that the managed ~/.ssh/config uses the Bitwarden agent only when its
# socket exists, and otherwise leaves the agent in SSH_AUTH_SOCK in charge:
#
#   tests/ssh-agent.sh
#
# Needs ssh, ssh-agent and sshd. Nothing in the real home is read or written:
# authentication runs against `sshd -i` behind ProxyCommand, with throwaway keys
# held by temporary agents.
# `A && pass || fail` is fine because pass cannot fail, and the quoted ~ is the
# literal text `ssh -G` prints.
# shellcheck disable=SC2015,SC2088
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
# /tmp rather than $TMPDIR: agent socket paths must stay short, and macOS's
# TMPDIR is long.
tmp=$(mktemp -d /tmp/ssh-agent-test.XXXXXX)
agents=
trap 'for pid in $agents; do kill "$pid" 2>/dev/null || true; done; rm -rf "$tmp"' EXIT
failures=0

pass() { echo "ok   $*"; }
fail() { echo "FAIL $*" >&2; failures=$((failures + 1)); }

sshd=$(command -v sshd || echo /usr/sbin/sshd)
[ -x "$sshd" ] || { echo "FAIL sshd not found" >&2; exit 1; }

# ssh expands ~ from the password database, not $HOME, so the repo's config is
# copied with the Bitwarden socket path moved into the scratch directory.
bitwarden=$tmp/bitwarden.sock
sed "s|~/\.bitwarden-ssh-agent\.sock|$bitwarden|g" \
  "$repo/chezmoi/private_dot_ssh/private_config" >"$tmp/config"
grep -q "$bitwarden" "$tmp/config" \
  || { echo "FAIL the config no longer names ~/.bitwarden-ssh-agent.sock" >&2; exit 1; }

# Starts an agent on the given socket and records its pid for cleanup.
start_agent() {
  out=$(ssh-agent -s -a "$1")
  pid=${out#*SSH_AGENT_PID=}
  agents="$agents ${pid%%;*}"
}

# A key that exists only inside the agent on the given socket.
agent_only_key() { # socket, name
  ssh-keygen -q -t ed25519 -N '' -C "$2" -f "$tmp/$2"
  SSH_AUTH_SOCK=$1 ssh-add -q "$tmp/$2"
  rm "$tmp/$2"
}

forwarded=$tmp/forwarded.sock
start_agent "$forwarded"
agent_only_key "$forwarded" forwarded

ssh-keygen -q -t ed25519 -N '' -f "$tmp/host_key"
cat >"$tmp/sshd_config" <<EOF
HostKey $tmp/host_key
AuthorizedKeysFile $tmp/authorized_keys
AuthenticationMethods publickey
StrictModes no
UsePAM no
EOF

# Public-key login with only what the config and SSH_AUTH_SOCK provide.
# Success is ssh reporting that it authenticated, not its exit status: on macOS
# a non-root sshd accepts the key and then fails to set up its audit session.
login() { # config file
  SSH_AUTH_SOCK=$forwarded ssh -F "$1" -n -o LogLevel=VERBOSE \
    -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ProxyCommand="$sshd -i -e -f $tmp/sshd_config 2>$tmp/sshd.log" \
    "$(id -un)@scratch.invalid" true >"$tmp/ssh.log" 2>&1 || true
  grep -q '^Authenticated to ' "$tmp/ssh.log"
}

expect_login() { # description, config file
  if login "$2"; then
    pass "$1"
  else
    fail "$1"
    cat "$tmp/ssh.log" "$tmp/sshd.log" >&2
  fi
}

# `ssh -G` prints the settings ssh would use for a host.
setting() { # keyword, host
  ssh -F "$tmp/config" -T -G "$2" | awk -v key="$1" '$1 == key { print $2 }'
}

expect_setting() { # description, keyword, host, expected value
  got=$(setting "$2" "$3")
  [ "$got" = "$4" ] && pass "$1" || fail "$1: $2 is '${got}', expected '$4'"
}

expect_github_pin() { # description of the case
  expect_setting "$1: github.com pinned to github.pub" identityfile github.com "~/.ssh/github.pub"
  expect_setting "$1: github.com offers only that key" identitiesonly github.com yes
}

# Without the Bitwarden socket.
cp "$tmp/forwarded.pub" "$tmp/authorized_keys"
: >"$tmp/empty_config"
expect_login "control: SSH_AUTH_SOCK agent works with an empty config" "$tmp/empty_config"
expect_setting "no socket: no identityagent override" identityagent github.com ""
expect_login "no socket: SSH_AUTH_SOCK agent works with the managed config" "$tmp/config"
expect_github_pin "no socket"

# With it, Bitwarden wins over an agent in SSH_AUTH_SOCK.
start_agent "$bitwarden"
agent_only_key "$bitwarden" vault
cp "$tmp/vault.pub" "$tmp/authorized_keys"
expect_setting "socket: identityagent is Bitwarden" identityagent github.com "$bitwarden"
expect_login "socket: Bitwarden agent is used over SSH_AUTH_SOCK" "$tmp/config"
expect_github_pin "socket"

if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "all checks passed"
