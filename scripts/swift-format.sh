#!/usr/bin/env bash
# Runs the official swift-format from the Swift 6.3 toolchain image, with the repo's .swift-format.
#   scripts/swift-format.sh lint   fail on any style violation
#   scripts/swift-format.sh fix    rewrite files in place
# CI uses the same script, so a local fix matches what CI checks.
set -euo pipefail

mode="${1:-lint}"
cd "$(dirname "$0")/.."

paths=()
for dir in App ShottKit ShottAction Tests UITests; do
  if [ -d "$dir" ]; then paths+=("$dir"); fi
done

case "$mode" in
  lint) args=(lint --strict --recursive) ;;
  fix) args=(format --in-place --recursive) ;;
  *) echo "usage: $0 lint|fix" >&2; exit 2 ;;
esac

docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/src" -w /src swift:6.3 \
  swift format "${args[@]}" "${paths[@]}"
