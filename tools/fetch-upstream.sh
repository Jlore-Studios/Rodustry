#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Fetches the pinned Mindustry and Arc sources (tools/upstream.env) into upstream/, which is gitignored: Rodustry
# never commits upstream source. Shallow, one commit each. Safe to run again: a checkout already at its pin is kept.
set -eu
cd "$(dirname "$0")/.."
. tools/upstream.env

fetch() { # <dir> <repo> <commit>
	dir=$1
	if [ -d "$dir/.git" ] && [ "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" = "$3" ]; then
		echo "fetch-upstream: $dir already at $3"
		return
	fi
	rm -rf "$dir"
	mkdir -p "$dir"
	git -C "$dir" init -q
	git -C "$dir" remote add origin "$2"
	GIT_LFS_SKIP_SMUDGE=1 git -C "$dir" fetch -q --depth 1 origin "$3"
	GIT_LFS_SKIP_SMUDGE=1 git -C "$dir" checkout -q FETCH_HEAD
	echo "fetch-upstream: $dir at $3"
}

fetch upstream/mindustry "$MINDUSTRY_REPO" "$MINDUSTRY_COMMIT"
fetch upstream/arc "$ARC_REPO" "$ARC_COMMIT"
