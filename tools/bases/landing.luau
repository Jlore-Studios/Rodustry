--!strict
-- Rodustry: original file (GPL-3.0).
-- Lets a campaign begin in any sector at once, for what plays or measures one: the planet's map says that each can be
-- reached, and that none has to launch there, so it is landed in with a core alone.
local landing = {}

-- PlanetDialog as the campaign loads it (src/api/Campaign).
function landing.open(PlanetDialog: any)
	function PlanetDialog.canSelect(): boolean
		return true
	end
	function PlanetDialog.isLocked(): boolean
		return false
	end
	function PlanetDialog.hasNoCandidate(): boolean
		return false
	end
	function PlanetDialog.findLauncher(): any
		return nil
	end
end

-- "serpulo-27" as a campaign takes a sector, or a preset's name as it is.
function landing.sector(text: string): any
	local planet, id = string.match(text, "^(%l+)%-(%d+)$")
	return if planet ~= nil then { planet = planet, id = tonumber(id) } else text
end

return table.freeze(landing)
