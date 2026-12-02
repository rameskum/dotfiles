#!/bin/sh
# Fails if any tracked file in the repo looks like it holds a secret value.
# Secrets are runtime-only (Bitwarden SSH agent, Infisical CLI); nothing is
# rendered into files. Names of env vars, references ($VAR, {{ template }})
# and public hostnames are fine. tests/no-secrets-selftest.sh proves the
# patterns below still catch each shape.
set -eu

cd "$(dirname "$0")/.."

# Known token formats. Provider keys may contain hyphens and underscores
# (sk-ant-api03-..., sk-proj-...).
formats='BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9_-]{32,}'
# A secret-named key (the keyword may be followed by more of the name, as in
# aws_secret_access_key) assigned a literal value: quoted or unquoted key, `:`
# or `=`, quoted or unquoted value. Values starting with $ or { are references.
assign='(api[_-]?key|secret|token|passw(or)?d)[A-Za-z0-9_-]*["'"'"']?[[:space:]]*[:=][[:space:]]*(["'"'"'][^"'"'"'$[:space:]{][^"'"'"'$]{7,}|[A-Za-z0-9_./+=-]{16,})'
pattern="$formats|$assign"

# This script holds the patterns itself, so it is excluded.
hits=$(git ls-files | grep -v '^tests/no-secrets.sh$' | xargs grep -nsEi -e "$pattern" || true)
if [ -n "$hits" ]; then
  echo "possible secrets:" >&2
  echo "$hits" >&2
  exit 1
fi
echo "ok   no secret-looking values in any tracked file"
