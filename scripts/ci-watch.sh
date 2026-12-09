#!/usr/bin/env bash
# Usage: ci-watch.sh <run-id>. Waits for a GitHub Actions run, reruns jobs cancelled for lack of a runner
# (up to 3 times), then prints each job's result and, on failure, the error lines from the failed steps.
# Exits 0 only when every job passed or was skipped, so `ci-watch.sh <id> && git push origin HEAD:main` is safe.
set -u
id=$1; reruns=0
while :; do
  status=$(gh run view "$id" --json status -q .status)
  if [ "$status" = completed ]; then
    jobs=$(gh run view "$id" --json jobs -q '.jobs[] | "\(.name)=\(.conclusion)"')
    if echo "$jobs" | grep -q '=cancelled' && [ $reruns -lt 3 ]; then
      # A newer run of the same workflow on the same branch cancelled this one (concurrency): never rerun it, or the
      # rerun cancels the newer run in turn.
      read -r wf branch <<<"$(gh run view "$id" --json workflowDatabaseId,headBranch -q '"\(.workflowDatabaseId) \(.headBranch)"')"
      newest=$(gh run list --workflow "$wf" --branch "$branch" --limit 1 --json databaseId -q '.[0].databaseId')
      if [ -n "$newest" ] && [ "$newest" != "$id" ]; then echo "superseded by run $newest"; exit 3; fi
      reruns=$((reruns+1)); echo "rerun $reruns (cancelled, usually runner capacity)"; gh run rerun "$id" --failed; sleep 30; continue
    fi
    echo "$jobs"
    if echo "$jobs" | grep -Eqv '=(success|skipped)$'; then
      gh run view "$id" --log 2>/dev/null | grep -E 'error: -\[|: error:|recorded an issue|Test Case .*failed' | sort -u | grep -v '^\s*$' | cut -c1-260 | head -40
      exit 1
    fi
    exit 0
  fi
  sleep 30
done
