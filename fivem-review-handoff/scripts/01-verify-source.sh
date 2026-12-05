#!/usr/bin/env bash
# Phase 1: verify the fork's source against upstream citizenfx/fivem.
# Usage: 01-verify-source.sh [workdir]   (clones into a NEW directory under workdir)
set -euo pipefail
FORK=https://github.com/762-329/fivem-linux
UPSTREAM=https://github.com/citizenfx/fivem
EXP_HEAD=dc53c9da9bcde0e9f48abeee879e8a369d8eec33
EXP_UP=6381a41391cb21e66979af7a280201644bbd6760
EXP_TREE=ba319375e46616a6f78dbd1f8a4e3cf603b32eb0

W=${1:-$(mktemp -d)}; D="$W/fivem-linux-verify"
[ -e "$D" ] && { echo "refusing: $D exists"; exit 1; }
git clone -q --depth 2 --no-single-branch "$FORK" "$D"   # depth 2 includes the merge's parents
cd "$D"; git checkout -q master
fail=0; check(){ if [ "$2" = "$3" ]; then echo "PASS $1: $2"; else echo "FAIL $1: got $2, expected $3"; fail=1; fi; }

check "fork master HEAD" "$(git rev-parse HEAD)" "$EXP_HEAD"
check "HEAD second parent" "$(git rev-parse HEAD^2)" "$EXP_UP"
check "HEAD^2 tree" "$(git rev-parse 'HEAD^2^{tree}')" "$EXP_TREE"
git fetch -q --depth 1 "$UPSTREAM" "$EXP_UP"
check "upstream commit tree (fetched from citizenfx)" "$(git rev-parse 'FETCH_HEAD^{tree}')" "$EXP_TREE"

echo; git diff HEAD^2 HEAD --stat
n=$(git diff HEAD^2 HEAD --name-only | wc -l); check "changed file count" "$n" 7
expected_files=".github/workflows/build_wine_windows.yml
code/client/citicore/DllGameComponent.Win32.cpp
code/client/citicore/SEHTableHandler.Win32.cpp
code/client/launcher/UpdaterUI.cpp
code/premake5.lua
code/tools/ci/build_client.ps1
code/tools/ci/psm1/cfxPackClient.psm1"
check "changed file set" "$(git diff HEAD^2 HEAD --name-only | sort | md5sum | cut -c1-8)" "$(echo "$expected_files" | sort | md5sum | cut -c1-8)"
gl=$(git diff HEAD^2 HEAD --raw | awk '$1 ~ /160000/ || $2 ~ /160000/' | wc -l); check "submodule (gitlink) changes" "$gl" 0
bin=$(git diff HEAD^2 HEAD --numstat | awk '$1=="-"' | wc -l); check "binary files in diff" "$bin" 0

git diff HEAD^2 HEAD > "$W/fork-vs-upstream.patch"
echo; echo "Full diff written to $W/fork-vs-upstream.patch -- READ IT YOURSELF."
[ $fail = 0 ] && echo "ALL AUTOMATED CHECKS PASSED" || { echo "SOME CHECKS FAILED"; exit 1; }
