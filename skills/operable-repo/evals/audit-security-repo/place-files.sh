#!/usr/bin/env bash
# The fixture is the public security repo at a fixed commit, fetched shallowly
# instead of copied into this skill.
set -eu
readonly REPO=https://github.com/axjab/security.git
readonly COMMIT=1a01389817fbc0de3c8a38a5f2e9119ee5ed565a
git init -q security
git -C security remote add origin "$REPO"
if ! git -C security fetch -q --depth 1 origin "$COMMIT"; then
    echo "Could not fetch $REPO at $COMMIT (network or repository unavailable)" >&2
    exit 1
fi
git -C security checkout -q FETCH_HEAD
