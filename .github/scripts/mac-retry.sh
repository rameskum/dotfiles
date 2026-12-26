#!/bin/sh
# Run by .github/workflows/mac-retry.yml when a chezmoi run ends. When the Mac
# job ended only because GitHub had no Mac free, it starts that one job again
# after a wait, and after the last try says so on the commit. A Mac job that ran
# is never started again.
#
# Reads RUN_ID, GITHUB_REPOSITORY, GITHUB_SERVER_URL and GH_TOKEN. It watches
# every attempt itself, so it does not depend on a rerun started with the
# workflow token firing the workflow again.
set -eu

job_name='apply (macos-latest)'
no_mac='The job was not acquired by Runner of type hosted'
max_attempts=4
api=repos/$GITHUB_REPOSITORY
tab=$(printf '\t')

say() {
  echo "$*"
  [ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "$*" >>"$GITHUB_STEP_SUMMARY"
}

status() { # state, description (at most 140 characters)
  gh api "$api/statuses/$sha" -f state="$1" -f context='Mac runner' \
    -f description="$2" -f target_url="$url" >/dev/null
}

read_run() {
  run=$(gh api "$api/actions/runs/$RUN_ID" \
    --jq '[.run_attempt, .status, .event, .head_sha, .html_url, .head_repository.full_name, .head_branch] | @tsv')
  IFS=$tab read -r attempt state event sha url head_repo branch <<END
$run
END
}

while true; do
  read_run
  if [ "$state" != completed ]; then
    sleep 60
    continue
  fi

  job=$(gh api "$api/actions/runs/$RUN_ID/attempts/$attempt/jobs?per_page=100" \
    --jq ".jobs[] | select(.name == \"$job_name\") | [.id, .conclusion, .runner_id // 0, (.steps | length)] | @tsv")
  if [ -z "$job" ]; then
    say "This run has no Mac job."
    exit 0
  fi
  IFS=$tab read -r id conclusion runner steps <<END
$job
END

  # No runner and no steps also describes a job cancelled by hand while it was
  # queued, so GitHub's own message has to be there too.
  starved=false
  case $conclusion in
    cancelled | failure)
      if [ "$runner" = 0 ] && [ "$steps" = 0 ]; then
        messages=$(gh api "$api/check-runs/$id/annotations" --jq '.[].message')
        case $messages in *"$no_mac"*) starved=true ;; esac
      fi
      ;;
  esac

  if [ "$starved" = false ]; then
    # Replaces the message from an earlier give-up after a rerun by hand.
    if [ "$attempt" -gt "$max_attempts" ] && [ "$runner" != 0 ]; then
      status success "A later try got a Mac. See the $job_name check for its result."
    fi
    say "The Mac job ($conclusion) did not end for lack of a Mac. Nothing to retry."
    exit 0
  fi

  if [ "$attempt" -ge "$max_attempts" ]; then
    message="GitHub had no Mac free in $attempt tries. No more retries: re-run the job by hand."
    status failure "$message"
    echo "::error::$message $url"
    say "$message $url"
    exit 1
  fi

  case $attempt in
    1) wait=1800 ;;
    2) wait=3600 ;;
    *) wait=7200 ;;
  esac
  say "No Mac was free (try $attempt of $max_attempts). Trying again in $((wait / 60)) minutes."
  sleep "$wait"

  before=$attempt
  read_run
  if [ "$attempt" != "$before" ] || [ "$state" != completed ]; then
    continue
  fi
  if [ "$event" = pull_request ]; then
    head=$(git ls-remote "$GITHUB_SERVER_URL/$head_repo.git" "refs/heads/$branch")
    case $head in
      "$sha$tab"*) ;;
      *)
        say "The pull request moved on or its branch is gone. Not retrying the old commit."
        exit 0
        ;;
    esac
  fi

  gh api -X POST "$api/actions/jobs/$id/rerun" >/dev/null
  say "Started the Mac job again."
  while [ "$attempt" = "$before" ]; do
    sleep 30
    read_run
  done
done
