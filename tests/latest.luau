--!strict
-- Rodustry: original file (GPL-3.0).
-- latest(loader): whether `loader` made the content the port's static fields hold (Blocks.air, Items.copper). Making
-- content fills those fields in, so a helper that keeps a loader for several specs must make it again once a spec
-- between them has made its own: Vars.content can be put back, and the static fields stay the later loader's.
--
-- Rules.holders is one of them: Vars.init() empties it, and rules made after that have no default planet or loadout.
local Blocks = require("../src/core/content/Blocks")
local Rules = require("../src/core/game/Rules")

return function(loader: any): boolean
	return loader ~= nil
		and Blocks.air ~= nil
		and rawequal(loader:block("air"), Blocks.air)
		and Rules.holders.Planets.serpulo ~= nil
end
