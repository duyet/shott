#!/usr/bin/env bash
# Usage: ci-watch.sh <run-id>. Waits for a GitHub Actions run, reruns jobs cancelled for lack of a runner
# (up to 3 times), then prints each job's result and, on failure, the error lines from the failed steps.
set -u
id=$1; reruns=0
while :; do
  status=$(gh run view "$id" --json status -q .status)
  if [ "$status" = completed ]; then
    jobs=$(gh run view "$id" --json jobs -q '.jobs[] | "\(.name)=\(.conclusion)"')
    if echo "$jobs" | grep -q '=cancelled' && [ $reruns -lt 3 ] && \
       gh run view "$id" --log-failed 2>/dev/null | grep -qi 'not acquired by Runner\|lost communication'; then
      reruns=$((reruns+1)); echo "rerun $reruns (runner capacity)"; gh run rerun "$id" --failed; sleep 30; continue
    fi
    echo "$jobs"
    if echo "$jobs" | grep -qv '=success'; then
      gh run view "$id" --log-failed 2>/dev/null | grep -E 'error:|failed|XCTAssert|Expectation|recorded an issue' | grep -v '^\s*$' | cut -c1-260 | head -40
    fi
    exit 0
  fi
  sleep 30
done
