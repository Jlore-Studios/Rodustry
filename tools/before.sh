#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Lays out the code before a change, for bench/pair, tools/bases/pair and tools/frame/pair.sh to compare with: sh tools/before.sh
# [commit] [folder], origin/main in build/before without them. The game is that commit's, and what measures it is this checkout's, so
# that both play the same scene.
set -eu
cd "$(dirname "$0")/.."
commit=${1:-origin/main}
folder=${2:-build/before}
case "$folder" in
build/?*) ;;
*)
	echo "before: a folder in build/, which git ignores" >&2
	exit 1
	;;
esac
rm -rf "$folder"
mkdir -p "$folder"
git archive "$commit" src roblox data | tar x -C "$folder"
cp -r bench tests tools "$folder/"
ln -s "$PWD/upstream" "$folder/upstream"
echo "before: $(git rev-parse --short "$commit") in $folder"
