#!/usr/bin/env bash
# One snapshot of Shott's health for the shott-health skill: open work, CI on main, the release PR,
# the last TestFlight upload and the release gate. Read-only and safe to rerun. Crash events come from PostHog
# (see the skill).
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
echo
# The one answer to "may the release PR be merged now". A docs-only push starts no CI run, so the gate reads the
# newest run on main and checks none is waiting, not the run of the head commit.
echo "## Release gate"
hold=""
newest=$(gh run list --workflow ci.yml --branch main --limit 1 --json status,conclusion \
  -q '.[0] | "\(.status)/\(.conclusion // "-")"')
[ "$newest" = "completed/success" ] || hold+="the newest CI run on main is ${newest:-missing}; "
waiting=$(gh run list --workflow ci.yml --branch main --limit 10 --json status \
  -q '[.[] | select(.status != "completed")] | length')
[ "$waiting" = 0 ] || hold+="$waiting CI run(s) on main not finished; "
uploading=$(gh run list --workflow testflight.yml --limit 5 --json status \
  -q '[.[] | select(.status != "completed")] | length')
[ "$uploading" = 0 ] || hold+="a TestFlight run is in progress; "
notes=$(gh pr list --state open --json title,body,author,isCrossRepository \
  -q '.[] | select(.author.login == "app/github-actions" and (.isCrossRepository | not)
        and (.title | startswith("chore(main): release"))) | .body')
grep -Eq '^### (Features|Bug Fixes)' <<<"$notes" || hold+="no release PR from release-please lists a feat or fix; "
if [ -z "$hold" ]; then echo "PASS"; else echo "HOLD: ${hold%; }"; fi
