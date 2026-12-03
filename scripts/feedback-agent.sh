#!/usr/bin/env bash
# Fixes open TestFlight feedback issues with a headless Claude Code run, then ships per AGENTS.md.
# Cron runs it on the dev machine (see docs/testflight.md). Exits fast when there is nothing to do.
set -euo pipefail
export PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

# Its own clone, so a run never switches branches in the checkout you work in.
work="${SHOTT_AUTOPILOT_DIR:-$HOME/.local/share/shott-autopilot}"
log_dir="$HOME/.local/logs/shott"
mkdir -p "$log_dir"
exec 9>"$log_dir/feedback-agent.lock"
flock -n 9 || { echo "$(date -Is) another run is active"; exit 0; }

[ -d "$work/.git" ] || git clone -q https://github.com/duyet/shott.git "$work"
cd "$work"
open=$(gh issue list --label testflight-feedback --state open --json number -q 'length')
if [ "$open" = "0" ]; then
  echo "$(date -Is) no open feedback"
  exit 0
fi
echo "$(date -Is) $open open feedback issue(s)"

git fetch -q origin
git switch -q -f main
git reset -q --hard origin/main
git clean -qfd

read -r -d '' prompt <<'EOF' || true
You are the Shott maintainer on autopilot. Read AGENTS.md and follow it exactly.

Work through every open GitHub issue labelled testflight-feedback (gh issue list --label testflight-feedback --state open), oldest first:
1. Read it. Decide: actionable bug or UX problem in Shott's scope, a duplicate, or not actionable (needs the owner, a feature outside the core loop, unclear).
2. Actionable: make the smallest correct fix with a test, on branch fix/feedback-<number>. Run CI on the branch (gh workflow run ci.yml --ref <branch>) and wait with scripts/ci-watch.sh <run-id>. Fix until green. Then rebase on origin/main and git push origin HEAD:main (never force-push main). Comment on the issue with the commit and close it.
3. Duplicate: comment with the original issue and close it.
4. Not actionable: comment why, add the label needs-owner (create it if missing), leave it open, and do not touch it again on later runs.
5. After shipping at least one fix: wait for CI on main, then if the open "chore(main): release 0.1.x" PR is green, merge it (gh pr merge --squash) so it ships to TestFlight. Never use --auto.

Never commit secrets, never publish tester emails or screenshots, never force-push main. Skip issues labelled needs-owner. Finish with a short summary.
EOF

claude -p "$prompt" --model sonnet --dangerously-skip-permissions >>"$log_dir/feedback-agent.log" 2>&1
echo "$(date -Is) run finished"
