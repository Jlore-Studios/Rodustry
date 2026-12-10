--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's public API: the only module code outside this repository may require (docs/API.md). Rodustry-Official,
-- the private game, reaches the port through here and nowhere else. It grows milestone by milestone (docs/PLAN.md,
-- M15); until then it only says which upstream it ports.
--
-- An init.luau's "./" is its folder's parent (src/), so "./core/Upstream" is src/core/Upstream.luau, in Lune and in
-- Roblox alike. "@self/x" would be src/api/x.

local Upstream = require("./core/Upstream")

local Api = {
	upstream = Upstream,
}

return table.freeze(Api)
