#!/usr/bin/env bash
# Comments on the pinned "TestFlight builds" issue and mentions the repo owner,
# so GitHub sends a push or email when a build uploads, fails or is skipped.
set -euo pipefail

: "${TAG:?}"
: "${PHASE:?}"
: "${GH_TOKEN:?}"
: "${GH_REPO:?}"

title="TestFlight builds"
owner="${GH_REPO%%/*}"
version="${TAG#v}"
sha="${SHA:-}"
repo_url="https://github.com/${GH_REPO}"

case "$PHASE" in
  uploaded) status="Uploaded" ;;
  failed) status="Failed" ;;
  skipped) status="Skipped (signing secrets are missing)" ;;
  cancelled) status="Cancelled" ;;
  *) echo "Unknown phase: $PHASE" >&2; exit 1 ;;
esac

number=$(gh issue list --state all --search "in:title \"$title\"" \
  --limit 20 --json number,title,state,author \
  --jq "[.[] | select(.title == \"$title\" and (.author.login == \"$owner\" or .author.login == \"github-actions\"))] | sort_by(.state) | reverse | .[0].number // empty")

if [ -z "$number" ]; then
  gh label create release --color 0e8a16 --description "Release and TestFlight" 2>/dev/null || true
  url=$(gh issue create --title "$title" --label release \
    --body "One comment per TestFlight upload. The repo owner is mentioned on each, so GitHub sends a notification.")
  number="${url##*/}"
fi

gh issue reopen "$number" >/dev/null 2>&1 || true
gh issue pin "$number" >/dev/null 2>&1 || echo "::warning::Could not pin issue #$number. Pin it once from the issue page."

changelog=$(python3 .github/scripts/changelog-section.py "$version")

{
  echo "@${owner} TestFlight build **${status}**."
  echo
  echo "- Version: \`${TAG}\`"
  echo "- Build number: \`${BUILD_NUMBER:-unknown}\`"
  if [ -n "$sha" ]; then echo "- Commit: [\`${sha:0:7}\`](${repo_url}/commit/${sha})"; fi
  echo "- Run: ${RUN_URL:-${repo_url}/actions}"
  if [ -n "$changelog" ]; then
    echo
    echo "<details><summary>Changelog</summary>"
    echo
    echo "$changelog"
    echo
    echo "</details>"
  fi
} > "${RUNNER_TEMP:-/tmp}/testflight-notify.md"

gh issue comment "$number" --body-file "${RUNNER_TEMP:-/tmp}/testflight-notify.md"
