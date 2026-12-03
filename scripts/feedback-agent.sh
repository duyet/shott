#!/usr/bin/env bash
# Runs the shott-health skill headless: triage and fix open feedback, crash and bug issues, then ship per AGENTS.md.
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
# Work only when there is something to do: an open feedback, crash or bug issue not waiting on the owner.
open=0
for label in testflight-feedback crash bug; do
  n=$(gh issue list --label "$label" --state open --json labels \
    -q '[.[] | select([.labels[].name] | index("needs-owner") | not)] | length')
  open=$((open + n))
done
if [ "$open" = "0" ]; then
  echo "$(date -Is) nothing to work"
  exit 0
fi
echo "$(date -Is) $open open issue(s) to work"

git fetch -q origin
git switch -q -f main
git reset -q --hard origin/main
git clean -qfd

prompt="You are Shott's maintainer on autopilot. Read and follow .claude/skills/shott-health/SKILL.md from start to finish."

claude -p "$prompt" --model sonnet --dangerously-skip-permissions >>"$log_dir/feedback-agent.log" 2>&1
echo "$(date -Is) run finished"
