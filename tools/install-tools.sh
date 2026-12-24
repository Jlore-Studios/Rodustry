#!/bin/sh
# Rodustry: original file (GPL-3.0).
# Installs the toolchain rokit.toml pins into .tools/bin, for Linux x86_64 (CI runners and cloud sessions).
# It downloads each tool's release asset directly, so it needs no GitHub API access. A person's computer uses
# `rokit install` instead, which reads the same rokit.toml.
#
#   sh tools/install-tools.sh            install what is missing
#   . tools/env.sh                       put .tools/bin on PATH in this shell
set -eu
cd "$(dirname "$0")/.."
BIN=.tools/bin
mkdir -p "$BIN" .tools/dl

# The asset each tool publishes for Linux x86_64, with {v} standing for the version.
asset() {
	case "$1" in
	rojo) echo "rojo-{v}-linux-x86_64.zip" ;;
	lune) echo "lune-{v}-linux-x86_64.zip" ;;
	stylua) echo "stylua-linux-x86_64.zip" ;;
	selene) echo "selene-{v}-linux.zip" ;;
	luau-lsp) echo "luau-lsp-linux-x86_64.zip" ;;
	*) echo "install-tools: no asset pattern for $1" >&2; exit 1 ;;
	esac
}
# The release tag each tool uses for a version: some prefix a v, some don't.
tag() {
	case "$1" in
	selene | luau-lsp) echo "$2" ;;
	*) echo "v$2" ;;
	esac
}

grep -E '^[a-z-]+ = "' rokit.toml | while IFS= read -r line; do
	name=$(echo "$line" | sed -E 's/^([a-z-]+) = .*/\1/')
	spec=$(echo "$line" | sed -E 's/^[a-z-]+ = "([^"]+)".*/\1/')
	repo=${spec%@*}
	version=${spec#*@}
	stamp="$BIN/.$name-$version"
	if [ -f "$stamp" ] && [ -x "$BIN/$name" ]; then
		continue
	fi
	file=$(asset "$name" | sed "s/{v}/$version/")
	url="https://github.com/$repo/releases/download/$(tag "$name" "$version")/$file"
	echo "install-tools: $name $version"
	curl -fsSL --retry 4 --retry-delay 2 -o ".tools/dl/$file" "$url"
	rm -rf ".tools/dl/$name" && mkdir -p ".tools/dl/$name"
	unzip -q -o ".tools/dl/$file" -d ".tools/dl/$name"
	found=$(find ".tools/dl/$name" -type f -name "$name" | head -n 1)
	if [ -z "$found" ]; then
		echo "install-tools: $file has no $name binary" >&2
		exit 1
	fi
	mv "$found" "$BIN/$name"
	chmod +x "$BIN/$name"
	rm -f "$BIN/.$name-"*
	touch "$stamp"
done

# luau-lsp needs Roblox's type definitions to check roblox/. Pinned to the luau-lsp release above.
lsp=$(grep -E '^luau-lsp = ' rokit.toml | sed -E 's/.*@([^"]+)".*/\1/')
defs=.tools/globalTypes.d.luau
if [ ! -f "$defs.$lsp" ]; then
	curl -fsSL --retry 4 --retry-delay 2 -o "$defs" \
		"https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/$lsp/scripts/globalTypes.d.luau"
	rm -f "$defs".* && touch "$defs.$lsp"
fi

# selene lints roblox/ with Roblox's API list, which it fetches itself. It trusts only its own certificates, so in a cloud
# session, behind a proxy, it can't. There it starts from a copy of that list, on the branch selene-roblox-std (its README
# says how it was made). CI has no such proxy, and lints with the newest.
list="${XDG_CACHE_HOME:-$HOME/.cache}/selene/roblox.yml"
if [ -z "${CI:-}" ] && [ ! -f "$list" ]; then
	mkdir -p "$(dirname "$list")"
	curl -fsSL --retry 4 --retry-delay 2 -o "$list" \
		"https://raw.githubusercontent.com/Jlore-Studios/Rodustry/selene-roblox-std/roblox.yml" || rm -f "$list"
fi
echo "install-tools: done ($BIN)"
