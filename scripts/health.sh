#!/usr/bin/env bash
# One snapshot of Shott's health for the shott-health skill: open work, CI on main, the release PR,
# and the last TestFlight upload. Read-only and safe to rerun. Crash events come from PostHog (see the skill).
set -euo pipefail
cd "$(dirname "$0")/.."

echo "## Open issues to work (label testflight-feedback, crash or bug, not needs-owner)"
for label in testflight-feedback crash bug; do
  gh issue list --label "$label" --state open --limit 50 \
    --json number,title,labels,createdAt \
    -q '.[] | select([.labels[].name] | index("needs-owner") | not) | "#\(.number) [\(.createdAt[:10])] \(.title)"'
done | sort -u
echo
echo "## Waiting on the owner (needs-owner)"
gh issue list --label needs-owner --state open --limit 50 -q '.[] | "#\(.number) \(.title)"' --json number,title
echo
echo "## CI on main (last 3)"
gh run list --workflow ci.yml --branch main --limit 3 --json conclusion,status,headSha,displayTitle \
  -q '.[] | "\(.status)/\(.conclusion // "-") \(.headSha[:7]) \(.displayTitle)"'
echo
echo "## Release PR"
gh pr list --state open --json number,title,statusCheckRollup \
  -q '.[] | select(.title | startswith("chore(main): release")) | "#\(.number) \(.title) checks: \([.statusCheckRollup[]?.conclusion] | unique | join(","))"'
echo
echo "## Last TestFlight upload"
gh run list --workflow testflight.yml --limit 1 --json conclusion,headBranch,createdAt \
  -q '.[] | "\(.conclusion // "running") \(.headBranch) \(.createdAt[:16])"'
