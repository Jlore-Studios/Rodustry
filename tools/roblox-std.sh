#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Gets selene's list of Roblox's API (its standard library `roblox`), which it otherwise downloads by itself as it lints:
# once, and one failed download is a red run. This tries again, for some two minutes. Where all fail, a list from before
# is good enough (CI's lint job keeps one from its earlier runs); selene uses it and says so. Without one, this fails.
#
#   sh tools/roblox-std.sh
set -u

for wait in 2 5 15 30 60 0; do
	if selene update-roblox-std; then
		exit 0
	fi
	echo "roblox-std: the download failed" >&2
	sleep "$wait"
done

saved="${XDG_CACHE_HOME:-$HOME/.cache}/selene/roblox.yml"
if [ -s "$saved" ]; then
	echo "roblox-std: no download worked, so the lint uses the list from before ($saved)" >&2
	exit 0
fi
echo "roblox-std: no download worked, and there is no list from before" >&2
exit 1
