#!/bin/bash
# Waits (up to $1 minutes) for GitHub's answer to the last pushed commit and prints the errors.
cd "$(dirname "$0")/.."; sha=$(git rev-parse HEAD); for i in $(seq 1 $((${1:-9} * 3))); do git fetch -q --depth 1 origin +refs/heads/results:refs/ci/results 2>/dev/null; m=$(git log -1 --format=%s refs/ci/results 2>/dev/null); case "$m" in "$sha"*) break;; esac; m=; sleep 20; done
[ -n "$m" ] || { echo "no answer yet"; exit 1; }
rm -rf .ci; mkdir .ci; git archive refs/ci/results | tar -x -C .ci; echo "$m"
grep -hE "^e: |error:|went wrong|Could not|BUILD|FAILED" .ci/android/android.txt | sed -E 's#file:///home[^ ]*/maqraa/##' | cut -c1-260 | head -80; echo ----; cut -c1-260 .ci/ios/ios.txt | head -80
