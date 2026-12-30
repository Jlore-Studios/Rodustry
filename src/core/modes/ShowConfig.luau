--!strict
-- Rodustry: original file (GPL-3.0).
-- Every number of the mode "show" but its scenes (ShowScenes). Show.new takes changes to it: ShowConfig.with({ life = 3600 }).

export type ShowConfig = {
	planet: string,
	-- How many scenes are side by side, how far their middles are apart, and how far from there the open ground goes, all in tiles.
	columns: number,
	apartX: number,
	apartY: number,
	reachX: number,
	reachY: number,
	-- How far noise moves the edge of that ground, and that noise's scale, in tiles. The same for the patches.
	edgeWobble: number,
	edgeScale: number,
	patchWobble: number,
	patchScale: number,
	-- The scale of the noise that chooses the ground, and how far it is spread, so that the outer kinds come too.
	floorScale: number,
	floorSpread: number,
	-- One tile in so many has a boulder.
	boulders: number,

	-- What every core holds, to its brim, however much is taken.
	stock: { string },
	-- How often, in ticks, the cores are filled and what is damaged is seen to.
	keepTicks: number,
	-- Which share of its health a block gets back each time.
	mends: number,
	-- After how many ticks a block that is gone is there again, unless the scene's own builders have been quicker, and a unit of the crew.
	restoreTicks: number,
	-- For how many ticks an attacker lives at most: one can be stuck.
	life: number,
	-- How far from its place an attacker comes, in tiles.
	spread: number,
	-- After how many ticks a scene at which nobody looks rests, if the host says where somebody does (Show.look): its battle is on by then.
	ready: number,
	-- How far from a scene's open ground a place that somebody looks at still counts as one of it, in tiles: a gun that stands at its edge is seen.
	seenFrom: number,
	-- How much stronger the blocks of a scene are than a player's.
	blockHealth: number,

	-- The floor of a scene's path, how many tiles it reaches to each side of its middle line, and the wall beside it.
	pathFloor: string,
	pathReach: number,
	pathWall: string,
	-- How far round the path's end the ground is free of both, for the core there.
	pathFree: number,
}

local ShowConfig = {}

local defaults: ShowConfig = {
	planet = "serpulo",
	columns = 2,
	apartX = 128,
	apartY = 92,
	reachX = 54,
	reachY = 29,
	edgeWobble = 5,
	edgeScale = 14,
	patchWobble = 2,
	patchScale = 7,
	floorScale = 34,
	floorSpread = 2.4,
	boulders = 70,

	stock = { "copper", "lead", "graphite", "coal", "silicon", "titanium", "metaglass", "sand" },
	keepTicks = 300,
	mends = 0.12,
	restoreTicks = 900,
	life = 5400,
	spread = 3,
	ready = 1200,
	seenFrom = 4,
	blockHealth = 3,

	pathFloor = "metal-floor",
	pathReach = 1,
	pathWall = "dark-metal",
	pathFree = 3,
}

-- The defaults with some fields changed. A field that isn't one errors.
function ShowConfig.with(changes: { [string]: any }?): ShowConfig
	local config: any = table.clone(defaults)
	for field, value in (changes or {}) :: { [string]: any } do
		if config[field] == nil then
			error(`ShowConfig: no field "{field}"`, 2)
		end
		config[field] = value
	end
	return table.freeze(config)
end

return table.freeze(ShowConfig)
