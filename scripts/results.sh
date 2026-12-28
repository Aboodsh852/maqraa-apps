#!/bin/bash
# bash scripts/results.sh android|ios [minutes]   waits for GitHub's answer to the last commit that touched that app
cd "$(dirname "$0")/.."; a=$1; sha=$(git log -1 --format=%H -- "$a" ".github/workflows/$a.yml"); m=
for i in $(seq 1 $((${2:-20} * 3))); do git fetch -q --depth 1 origin "+refs/heads/results-$a:refs/ci/$a" 2>/dev/null; m=$(git log -1 --format=%s "refs/ci/$a" 2>/dev/null); case "$m" in "$sha"*) break;; esac; m=; sleep 20; done
[ -n "$m" ] || { echo "no answer yet"; exit 1; }
rm -rf ".ci/$a"; mkdir -p ".ci/$a"; git archive "refs/ci/$a" | tar -x -C ".ci/$a"; echo "$m"
f=$(find ".ci/$a" -name "$a.txt" | head -1); [ -n "$f" ] || { echo "no log came back"; exit 1; }
grep -E "^e: |error:|went wrong|Could not|BUILD|FAILED|Test.*>" "$f" | sed -E 's#file:///home[^ ]*/maqraa/##' | sort -u | cut -c1-300 | head -120
