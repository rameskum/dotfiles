#!/bin/sh
# Proves tests/no-secrets.sh catches each secret shape in every part of the
# tree and passes on a clean one. Runs in a scratch git repo; values are
# synthetic and assembled from pieces so this file does not trip the scanner.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

mkdir -p "$scratch/tests"
cp "$root/tests/no-secrets.sh" "$scratch/tests/no-secrets.sh"
cd "$scratch"
git init -q .
git config user.email test@example.invalid
git config user.name test

filler=AbCdEf0123456789AbCdEf0123456789
aws=AKIA
pk="PRIVATE KEY"
shapes="quoted-json-key|{\"apiKey\": \"${filler}\"}
unquoted-yaml|API_TOKEN: ${filler}
unquoted-env|export MY_SECRET=${filler}
aws-secret|aws_secret_access_key = ${filler}
secret-key-env|SECRET_KEY=\"${filler}\"
password-suffix|DB_PASSWORD_PROD=${filler}
single-quoted|password = '${filler}'
hyphen-provider-key|sk-ant-api03-${filler}-${filler}
openai-project-key|sk-proj-${filler}_${filler}
github-token|ghp_${filler}abcd
aws-key|${aws}0123456789ABCDEF
private-key|-----BEGIN OPENSSH ${pk}-----"

echo "clean" > README.md
git add -A
git commit -qm base
sh tests/no-secrets.sh >/dev/null 2>&1 || { echo "FAIL control: clean tree rejected" >&2; exit 1; }

# References and templates are not secret values.
# shellcheck disable=SC2016 # literal $ and {{ }} are the point
printf '%s\n' 'GITHUB_TOKEN: ${{ github.token }}' 'token=$(gh auth token)' \
  'password: {{ .pw }}' 'INFISICAL_DOMAIN: https://secrets.example.com/api' > allowed.txt
git add -A
sh tests/no-secrets.sh >/dev/null 2>&1 || { echo "FAIL control: allowed references rejected" >&2; exit 1; }
git rm -q -f allowed.txt

for dir in home chezmoi .github tests 'Application Support' .; do
  while IFS='|' read -r name value; do
    mkdir -p "$dir"
    printf '%s\n' "$value" > "$dir/probe.txt"
    git add -A
    if sh tests/no-secrets.sh >/dev/null 2>&1; then
      echo "FAIL $name not caught in $dir/" >&2
      touch "$scratch/failed"
    fi
    git rm -q -f "$dir/probe.txt"
  done <<EOF
$shapes
EOF
done
[ ! -e "$scratch/failed" ] || exit 1
echo "ok   no-secrets.sh catches every shape in home/, chezmoi/, .github/, tests/, a path with a space and the root"
