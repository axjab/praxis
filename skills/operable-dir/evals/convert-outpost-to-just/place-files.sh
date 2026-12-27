#!/usr/bin/env bash
# The fixture is the public outpost repo at a fixed commit, fetched shallowly
# instead of copied into this skill.
set -eu
readonly REPO=https://github.com/axjab/hunters-dream.git
readonly COMMIT=3d0ba521e2ab388316e4c2861c259972be1af929
git init -q hunters-dream
git -C hunters-dream remote add origin "$REPO"
if ! git -C hunters-dream fetch -q --depth 1 origin "$COMMIT"; then
    echo "Could not fetch $REPO at $COMMIT (network or repository unavailable)" >&2
    exit 1
fi
git -C hunters-dream checkout -q FETCH_HEAD
