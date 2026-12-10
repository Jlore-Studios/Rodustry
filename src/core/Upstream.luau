--!strict
-- Rodustry: original file (GPL-3.0).
-- The upstream sources this port translates, as the code sees them: the same pins as tools/upstream.env
-- (tests/Upstream.spec.luau holds the two together). Every derived file's header names MINDUSTRY_TAG or
-- ARC_COMMIT's short form, and the tracker (port/status.json) is built from these commits.

local Upstream = {
	MINDUSTRY_REPO = "https://github.com/Anuken/Mindustry",
	MINDUSTRY_TAG = "v160.8",
	MINDUSTRY_COMMIT = "19a0f40d44514f4802a8b79770456e7e32e34da0",
	ARC_REPO = "https://github.com/Anuken/Arc",
	ARC_COMMIT = "7445105cd2683daf5b9ac7033ebb07265d3e814d",
}

return table.freeze(Upstream)
