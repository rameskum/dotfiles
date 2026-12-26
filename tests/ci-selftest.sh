#!/bin/sh
# Tests the two CI decisions with runs and pull requests from this repo:
# whether a change needs the Mac check (.github/scripts/mac-needed.sh), and
# whether a finished Mac job is started again (.github/scripts/mac-retry.sh,
# against a fake gh, git and sleep). Needs jq.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

failed=0
pass() { echo "ok   $1"; }
fail() {
  echo "FAIL $1" >&2
  failed=1
}

# --- which changes need the Mac ---

rule() { # expected, name, paths...
  expected=$1 name=$2
  shift 2
  got=$(printf '%s\n' "$@" | "$root/.github/scripts/mac-needed.sh" 2>/dev/null)
  if [ "$got" = "$expected" ]; then pass "mac=$expected: $name"; else fail "$name: mac=$got, expected $expected"; fi
}

rule true "PR 34" .github/dependabot.yml .github/workflows/chezmoi.yml
rule true "PR 35" README.md chezmoi/dot_zshrc.tmpl tests/shell-pty.py
rule true "PR 37" README.md chezmoi/.chezmoitemplates/runtime-path.zsh tests/verify-zsh.sh
rule true "PR 38" README.md chezmoi/dot_zshrc.tmpl chezmoi/private_dot_config/starship.toml tests/shell-pty.py
rule false "PR 39" home/AGENTS.md
rule false "documents and agent texts" README.md AGENTS.md chezmoi/private_dot_agents/skills/babysit/SKILL.md chezmoi/private_dot_agents/skills/find-work/SKILL.md
rule false "Linux-only files" chezmoi/private_dot_config/systemd/user/brain-sync.timer \
  chezmoi/private_dot_local/private_share/private_applications/ghostty_ghostty.desktop \
  chezmoi/.chezmoiscripts/run_onchange_before_10-apt-packages.sh.tmpl chezmoi/.chezmoidata/packages.yaml
rule false "nothing changed" ""
rule true "a new kind of file" README.md chezmoi/dot_newrc
rule true "a template named .md" chezmoi/.chezmoitemplates/agents.md
rule true "the rule itself" .github/scripts/mac-needed.sh

# --- when the Mac job is started again ---

mkdir "$work/bin"
# gh answers GETs from the files of the current attempt, applying --jq with the
# real jq, and records writes. A rerun moves on to the next attempt.
cat >"$work/bin/gh" <<'FAKE'
#!/bin/sh
set -eu
shift # api
method=GET path= filter=. fields=
while [ $# -gt 0 ]; do
  case $1 in
    -X) method=$2; shift ;;
    -f) method=POST; fields="$fields $2"; shift ;;
    --jq) filter=$2; shift ;;
    *) path=$1 ;;
  esac
  shift
done
n=$(cat "$CASE/attempt")
if [ "$method" = POST ]; then
  echo "$path$fields" >>"$CASE/writes"
  case $path in */rerun) echo $((n + 1)) >"$CASE/attempt" ;; esac
  exit 0
fi
case $path in
  */check-runs/*) id=${path%/annotations}; file=notes-${id##*/} ;;
  */jobs\?*) file=jobs-$n ;;
  *) jq -r --argjson n "$n" ".run_attempt = \$n | $filter" "$CASE/run"; exit 0 ;;
esac
jq -r "$filter" "$CASE/$file"
FAKE
cat >"$work/bin/git" <<'FAKE'
#!/bin/sh
cat "$CASE/branch"
FAKE
cat >"$work/bin/sleep" <<'FAKE'
#!/bin/sh
echo "$1" >>"$CASE/sleeps"
FAKE
chmod +x "$work/bin/"*

not_acquired='The job was not acquired by Runner of type hosted even after multiple attempts'

new_case() { # name, event, head sha, first attempt
  CASE=$work/$1
  export CASE
  mkdir "$CASE"
  : >"$CASE/writes"
  : >"$CASE/sleeps"
  echo "$4" >"$CASE/attempt"
  printf '%s\trefs/heads/topic\n' "$3" >"$CASE/branch"
  cat >"$CASE/run" <<JSON
{"status":"completed","event":"$2","head_sha":"$3","html_url":"https://example.invalid/run",
 "head_repository":{"full_name":"rameskum/dotfiles"},"head_branch":"topic"}
JSON
}

mac_job() { # attempt, job id, conclusion, runner id, step count, message
  jq -n --argjson id "$2" --arg c "$3" --argjson r "$4" --argjson s "$5" \
    '{jobs: [{id: 1, name: "apply (ubuntu-latest)", conclusion: "success", runner_id: 2, steps: [1]},
             {id: $id, name: "apply (macos-latest)", conclusion: $c, runner_id: $r, steps: [range($s)]}]}' \
    >"$CASE/jobs-$1"
  jq -n --arg m "$6" 'if $m == "" then [] else [{message: $m}] end' >"$CASE/notes-$2"
}

retry() { # expected exit status, name
  status=0
  PATH=$work/bin:$PATH RUN_ID=1 GITHUB_REPOSITORY=rameskum/dotfiles \
    GITHUB_SERVER_URL=https://github.com GITHUB_STEP_SUMMARY='' \
    "$root/.github/scripts/mac-retry.sh" >"$CASE/log" 2>&1 || status=$?
  [ "$status" = "$1" ] || {
    fail "$2: exit $status, expected $1"
    cat "$CASE/log" >&2
  }
}

reruns() { sed -n 's|.*/actions/jobs/\([0-9]*\)/rerun$|\1|p' "$CASE/writes" | tr '\n' ' '; }
waits() { tr '\n' ' ' <"$CASE/sleeps"; }
check() { # name, got, expected
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1: got '$2', expected '$3'"; fi
}

# PR 34, run 51497504130: no Mac in any of its four attempts.
sha=dec0f239a174920740d823558bfe2341c27162f8
new_case pr34 pull_request $sha 1
mac_job 1 159147825127 cancelled 0 0 "$not_acquired"
mac_job 2 159155471171 cancelled 0 0 "$not_acquired"
mac_job 3 159485953738 cancelled 0 0 "$not_acquired"
mac_job 4 159837998038 cancelled 0 0 "$not_acquired"
retry 1 "PR 34"
check "PR 34: the Mac job is started again three times" "$(reruns)" "159147825127 159155471171 159485953738 "
check "PR 34: waits 30, 60 and 120 minutes" "$(waits)" "1800 30 3600 30 7200 30 "
check "PR 34: then says it gave up, on the commit" \
  "$(grep -c "statuses/$sha state=failure context=Mac runner description=GitHub had no Mac free in 4 tries" "$CASE/writes")" 1

# PR 35, run 51627547938, then PR 37's Mac job that got a runner.
new_case pr35 pull_request 1045ce19663bccaab2e08310216d3d7d3d64f7d1 1
mac_job 1 159578507616 cancelled 0 0 "$not_acquired"
mac_job 2 159659213057 success 1000004644 12 ""
retry 0 "PR 35"
check "PR 35: retried once, done when the Mac job runs" "$(reruns)" "159578507616 "
check "PR 35: no message on the commit" "$(grep -c statuses "$CASE/writes" || true)" 0

# PR 38, run 51722820235: the Mac job passed.
new_case pr38 pull_request 8ea877bb67357068dc2ca39daeec0cd022414e97 1
mac_job 1 159893309090 success 1000004670 12 ""
retry 0 "PR 38"
check "PR 38: a passed Mac job is left alone" "$(reruns)$(waits)" ""

# Run 46584810769: the Mac job ran and failed.
new_case failed pull_request 4a2c68e 1
mac_job 1 142427980143 failure 1000004191 10 ""
retry 0 "a Mac job that failed"
check "a Mac job that ran and failed is never retried" "$(reruns)$(waits)" ""

# Cancelled by hand while queued: no runner, but not GitHub's message.
new_case by-hand pull_request abc 1
mac_job 1 7 cancelled 0 0 "The operation was canceled."
retry 0 "cancelled by hand"
check "a job cancelled by hand is not retried" "$(reruns)$(waits)" ""

# PR 39, run 51879648496, had its branch deleted by the merge.
new_case gone pull_request 1f50b01b104952c77b613b77b988b3397093ac4f 2
mac_job 2 160403670603 cancelled 0 0 "$not_acquired"
: >"$CASE/branch"
retry 0 "branch gone"
check "a pull request that moved on is not retried" "$(reruns)$(waits)" "3600 "

# Run 51679952855, a push to main: retried whatever main points at now.
new_case push push 6849dc09569977911fe3c6640710abeaa33d9256 1
mac_job 1 159752717365 cancelled 0 0 "$not_acquired"
mac_job 2 8 success 3 12 ""
: >"$CASE/branch"
retry 0 "push to main"
check "a push to main is retried" "$(reruns)" "159752717365 "

# A rerun by hand after giving up got a Mac.
new_case later pull_request abc 5
mac_job 5 9 success 3 12 ""
retry 0 "later success"
check "a later try replaces the give-up message" "$(grep -c 'statuses/abc state=success' "$CASE/writes")" 1

# A change that did not need the Mac has no Mac job.
new_case none pull_request abc 1
echo '{"jobs": [{"name": "apply (ubuntu-latest)"}]}' >"$CASE/jobs-1"
retry 0 "no Mac job"
check "a run without a Mac job is left alone" "$(reruns)$(waits)" ""

exit "$failed"
