--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player builds, for tools/bases/awake and pair: so many rows of belts that run full on either side of the core, with routers and walls between
-- them, and turrets above and below. With 14 some 1,400 buildings, where the ground of the sector has room.
return function(load: (path: string) -> any, rows: number)
	local Blocks, Vars = load("src/core/content/Blocks"), load("src/core/Vars")
	local team, half = Vars.state.rules.defaultTeam, 2 * rows + 1
	local core, copper = team:core(), Vars.content:item("copper")
	local function put(x: number, y: number, block: any, config: any?)
		local tile = Vars.world:tile(core:tileX() + x, core:tileY() + y)
		if tile == nil or (math.abs(x) <= 3 and math.abs(y) <= 3) then
			return
		end
		tile:setNet(block, team, 0)
		if config ~= nil and tile.build ~= nil then
			tile.build:configureAny(config)
		end
	end
	for row = -rows, rows, 2 do
		put(-half - 1, row, Blocks.itemSource, copper)
		put(half + 1, row, Blocks.itemVoid)
		for x = -half, half do
			put(x, row, if row % 4 == 0 then Blocks.titaniumConveyor else Blocks.conveyor)
			if x % 6 == 0 then
				put(x, row + 1, Blocks.router)
			elseif x % 2 == 0 then
				put(x, row + 1, Blocks.titaniumWall)
			end
		end
	end
	for x = -half + 1, half - 1, 4 do
		put(x, rows + 4, Blocks.duo)
		put(x, -rows - 3, Blocks.hail)
	end
end
