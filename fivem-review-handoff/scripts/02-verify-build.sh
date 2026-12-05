#!/usr/bin/env bash
# Phase 2: verify build provenance via the GitHub REST API, then download the release zip.
# Usage: 02-verify-build.sh <new-empty-download-dir>
# Uses `gh api` if available, otherwise unauthenticated curl to api.github.com (repo is public).
set -euo pipefail
R=762-329/fivem-linux; RUN=47016831684; TAG=build-1
EXP_SHA=dc53c9da9bcde0e9f48abeee879e8a369d8eec33
EXP_ZIP=386e2d3e11948cf18b325a6349a8e20d6dfc46206008b46ae5e2b90f494ec14a
OUT=${1:?usage: $0 <new-empty-dir>}
mkdir -p "$OUT"; [ -z "$(ls -A "$OUT")" ] || { echo "refusing: $OUT is not empty"; exit 1; }
api(){ if command -v gh >/dev/null && gh api "$1" 2>/dev/null; then :; else curl -sSf "https://api.github.com/$1"; fi; }
fail=0; check(){ if [ "$2" = "$3" ]; then echo "PASS $1: $2"; else echo "FAIL $1: got $2, expected $3"; fail=1; fi; }

run=$(api repos/$R/actions/runs/$RUN)
check "run head_sha" "$(jq -r .head_sha <<<"$run")" "$EXP_SHA"
check "run workflow path" "$(jq -r .path <<<"$run")" ".github/workflows/build_wine_windows.yml"
check "run event" "$(jq -r .event <<<"$run")" "workflow_dispatch"
check "run conclusion" "$(jq -r .conclusion <<<"$run")" "success"
echo "run started $(jq -r .run_started_at <<<"$run"), updated $(jq -r .updated_at <<<"$run"), actor $(jq -r .actor.login <<<"$run")"

api repos/$R/actions/runs/$RUN/jobs | jq -r '.jobs[].steps[] | "  step \(.number) \(.name): \(.conclusion)"'

rel=$(api repos/$R/releases/tags/$TAG)
check "release target" "$(jq -r .target_commitish <<<"$rel")" "$EXP_SHA"
check "release author" "$(jq -r .author.login <<<"$rel")" "github-actions[bot]"
check "asset uploader" "$(jq -r '.assets[0].uploader.login' <<<"$rel")" "github-actions[bot]"
check "asset digest (GitHub)" "$(jq -r '.assets[0].digest' <<<"$rel")" "sha256:$EXP_ZIP"
echo "release published_at $(jq -r .published_at <<<"$rel") (created_at is the commit date, not publish time)"
echo "releases in repo: $(api repos/$R/releases | jq length)  tags: $(api repos/$R/tags | jq -r '[.[].name]|join(",")')"

curl -sSfL -o "$OUT/fivem-client.zip" "https://github.com/$R/releases/download/$TAG/fivem-client.zip"
check "downloaded zip sha256" "$(sha256sum "$OUT/fivem-client.zip" | cut -d' ' -f1)" "$EXP_ZIP"
echo; echo "Optional: read the build log in the browser: https://github.com/$R/actions/runs/$RUN"
echo "(or evidence/phase2-build/job.log.gz in this package)"
[ $fail = 0 ] && echo "ALL AUTOMATED CHECKS PASSED" || { echo "SOME CHECKS FAILED"; exit 1; }
