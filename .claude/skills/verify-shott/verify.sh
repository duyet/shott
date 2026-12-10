#!/usr/bin/env bash
# Drive Shott for verification. There is no Mac: the app runs on GitHub Actions simulators through ci.yml.
# Usage (from the repo root):
#   verify.sh launch <branch> [only]     dispatch ci.yml on <branch>; only = ShottUITests/<Class>[/<test>] or ShottKitTests/...
#   verify.sh doctor <run-id>            read-only: is this run worth reading? (workflow, branch, head, status, load)
#   verify.sh wait <run-id>              wait for the run (scripts/ci-watch.sh: reruns capacity cancels, prints failures)
#   verify.sh evidence <run-id>          download captures, xcresults and failures to ${SHOTT_VERIFY_DIR:-~/.cache/shott-verify}/<run-id>
#   verify.sh cleanup <run-id>           cancel the run if it is still going and this user started it; never deletes evidence
set -euo pipefail
cmd=${1:-}; arg=${2:-}
EVID_ROOT=${SHOTT_VERIFY_DIR:-$HOME/.cache/shott-verify}
die(){ echo "verify: $*" >&2; exit 2; }
case "$cmd" in
launch)
  [ -n "$arg" ] || die "launch needs a branch"
  case "$arg" in main|v[0-9]*) die "never on main or a tag: an only= run must not stand as main's CI" ;; esac
  only=${3:-}
  if [ -n "$only" ] && [[ ! "$only" =~ ^Shott(Kit|UI)Tests(/[A-Za-z0-9_]+){0,2}$ ]]; then die "only=$only is not ShottUITests/<Class>[/<test>] or ShottKitTests/..."; fi
  git ls-remote --exit-code --heads origin "$arg" >/dev/null || die "branch $arg is not on origin: push it first"
  busy=$(gh run list --status in_progress --json workflowName --jq '[.[]|select(.workflowName=="CI" or .workflowName=="TestFlight")]|length')
  queued=$(gh run list --status queued --json workflowName --jq '[.[]|select(.workflowName=="CI" or .workflowName=="TestFlight")]|length')
  [ $((busy+queued)) -ge 3 ] && echo "verify: warning: $busy running + $queued queued macOS runs; a 4th queues for a long time" >&2
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  if [ -n "$only" ]; then gh workflow run ci.yml --ref "$arg" -f only="$only"; else gh workflow run ci.yml --ref "$arg"; fi
  for _ in $(seq 1 20); do
    id=$(gh run list --workflow ci.yml --branch "$arg" --event workflow_dispatch --limit 5 --json databaseId,createdAt --jq "[.[]|select(.createdAt >= \"$since\")][0].databaseId // empty")
    [ -n "$id" ] && { echo "$id"; exit 0; }
    sleep 3
  done
  die "dispatched, but no run appeared on $arg"
  ;;
doctor)
  [ -n "$arg" ] || die "doctor needs a run id"
  gh run view "$arg" --json workflowName,headBranch,headSha,status,conclusion,event,displayTitle,url \
    --jq '"workflow: \(.workflowName)\nbranch:   \(.headBranch)\nhead:     \(.headSha[0:7])\nevent:    \(.event)\nstatus:   \(.status) \(.conclusion // "")\nurl:      \(.url)"'
  read -r br sha <<<"$(gh run view "$arg" --json headBranch,headSha --jq '"\(.headBranch) \(.headSha)"')"
  tip=$(git ls-remote origin "refs/heads/$br" | cut -f1)
  if [ -n "$tip" ] && [ "$tip" != "$sha" ]; then echo "STALE: $br is now at ${tip:0:7}; this run tested ${sha:0:7}"; else echo "fresh: the run tests the branch tip"; fi
  gh run view "$arg" --json jobs --jq '.jobs[]|"  \(.name): \(.status) \(.conclusion // "")"'
  ;;
wait)
  [ -n "$arg" ] || die "wait needs a run id"
  exec "$(git rev-parse --show-toplevel)/scripts/ci-watch.sh" "$arg"
  ;;
evidence)
  [ -n "$arg" ] || die "evidence needs a run id"
  dir="$EVID_ROOT/$arg"; mkdir -p "$dir"
  gh run download "$arg" -n ui-screenshots -D "$dir/ui-screenshots" 2>/dev/null || echo "no ui-screenshots artifact (did the UI step run?)" >&2
  gh run download "$arg" -n TestResults -D "$dir/TestResults" 2>/dev/null || echo "no TestResults artifact" >&2
  log=$(gh run view "$arg" --log 2>/dev/null || true)
  {
    gh run view "$arg" --json headBranch,headSha,conclusion,url --jq '"run \(.url)\nbranch \(.headBranch) at \(.headSha[0:7]): \(.conclusion // "running")"'
    echo "--- tests that passed"
    grep -oE "Test Case '-\[[A-Za-z.]+ [A-Za-z0-9_]+\]' passed" <<<"$log" | sort -u || true
    echo "--- failures"
    grep -E "error: -\[|: error:|Test Case .*failed" <<<"$log" | sed -E 's/^[^\t]*\t[^\t]*\t[^ ]+ //' | sort -u | cut -c1-300 || true
    echo "--- passed only on retry"
    grep -E "passed on retry" <<<"$log" | sed -E 's/^[^\t]*\t[^\t]*\t[^ ]+ //' | sort -u || true
  } > "$dir/summary.txt"
  echo "$dir"; ls "$dir/ui-screenshots" 2>/dev/null | head -40
  ;;
cleanup)
  [ -n "$arg" ] || die "cleanup needs a run id"
  read -r st actor ev <<<"$(gh run view "$arg" --json status,event --jq '"\(.status) x \(.event)"')"
  me=$(gh api user --jq .login); who=$(gh api "repos/{owner}/{repo}/actions/runs/$arg" --jq .triggering_actor.login)
  if [ "$st" != completed ] && [ "$who" = "$me" ] && [ "$ev" = workflow_dispatch ]; then gh run cancel "$arg" && echo "cancelled $arg"; else echo "nothing to stop ($st, started by $who via $ev)"; fi
  echo "evidence kept in $EVID_ROOT/$arg"
  ;;
*) sed -n '2,9p' "$0"; exit 2 ;;
esac
