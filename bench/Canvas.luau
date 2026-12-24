--!strict
-- Rodustry: original file (GPL-3.0).
-- A bench map's buildings, laid out before there is a world: what stands on a taken tile, or off the map, is left out, so
-- that a base can be drawn over whatever ground it lands on. finish() then gives the buildings that need it a config or a
-- load, in the order they were put down.
local Vars: any = require("../src/core/Vars")

local Canvas = {}
Canvas.__index = Canvas

export type Placed = { block: string, x: number, y: number, rotation: number, team: string }
export type Finish = (build: any) -> ()

export type Canvas = typeof(setmetatable(
	{} :: {
		width: number,
		height: number,
		-- One byte a tile: whether something is there.
		taken: buffer,
		blocks: { Placed },
		finishing: { { placed: Placed, finish: Finish } },
	},
	Canvas
))

-- Sizes other than 1. finish() checks them against the content's.
local SIZES: { [string]: number } = {
	["silicon-smelter"] = 2,
	["graphite-press"] = 2,
	["kiln"] = 2,
	["pyratite-mixer"] = 2,
	["separator"] = 2,
	["pneumatic-drill"] = 2,
	["laser-drill"] = 3,
	["titanium-wall-large"] = 2,
	["thorium-wall-large"] = 2,
	["mend-projector"] = 2,
	["overdrive-projector"] = 2,
	["force-projector"] = 3,
	["power-node-large"] = 2,
	["solar-panel-large"] = 3,
	["battery-large"] = 3,
	["steam-generator"] = 2,
	["differential-generator"] = 3,
	["thorium-reactor"] = 3,
	["impact-reactor"] = 4,
	["surge-tower"] = 2,
	["cryofluid-mixer"] = 2,
	["water-extractor"] = 2,
	["rotary-pump"] = 2,
	["liquid-container"] = 2,
	["liquid-tank"] = 3,
	["electric-heater"] = 2,
	["phase-heater"] = 2,
	["heat-router"] = 3,
	["heat-redirector"] = 3,
	["carbide-crucible"] = 3,
	["silicon-arc-furnace"] = 3,
	["oxidation-chamber"] = 3,
	["atmospheric-concentrator"] = 3,
	["electrolyzer"] = 3,
	["core-shard"] = 3,
	["core-foundation"] = 4,
	["core-bastion"] = 4,
	["cultivator"] = 2,
	["container"] = 2,
	["vault"] = 3,
	["wave"] = 2,
	["lancer"] = 2,
	["salvo"] = 2,
	["ripple"] = 3,
	["cyclone"] = 3,
	["scatter"] = 2,
	["swarmer"] = 2,
	["segment"] = 2,
	["fuse"] = 3,
	["spectre"] = 4,
	["meltdown"] = 4,
	["ground-factory"] = 3,
	["air-factory"] = 3,
	["logic-processor"] = 2,
	["hyper-processor"] = 3,
	["memory-bank"] = 2,
	["logic-display"] = 3,
	["large-logic-display"] = 6,
}

function Canvas.new(width: number, height: number): Canvas
	return setmetatable({
		width = width,
		height = height,
		taken = buffer.create(width * height),
		blocks = {},
		finishing = {},
	}, Canvas)
end

function Canvas.size(block: string): number
	return SIZES[block] or 1
end

function Canvas.free(self: Canvas, x: number, y: number, size: number): boolean
	if x < 0 or y < 0 or x + size > self.width or y + size > self.height then
		return false
	end
	for ty = y, y + size - 1 do
		for tx = x, x + size - 1 do
			if buffer.readu8(self.taken, ty * self.width + tx) ~= 0 then
				return false
			end
		end
	end
	return true
end

function Canvas.take(self: Canvas, x: number, y: number)
	buffer.writeu8(self.taken, y * self.width + x, 1)
end

-- Puts down a block by its lowest tile, if there is room. Says whether it did.
function Canvas.put(
	self: Canvas,
	team: string,
	block: string,
	x: number,
	y: number,
	rotation: number?,
	finish: Finish?
): boolean
	local size = Canvas.size(block)
	if not self:free(x, y, size) then
		return false
	end
	for ty = y, y + size - 1 do
		for tx = x, x + size - 1 do
			self:take(tx, ty)
		end
	end
	local offset = (size - 1) // 2
	local placed = { block = block, x = x + offset, y = y + offset, rotation = rotation or 0, team = team }
	table.insert(self.blocks, placed)
	if finish ~= nil then
		table.insert(self.finishing, { placed = placed, finish = finish })
	end
	return true
end

-- Once the buildings stand in the world.
function Canvas.finish(self: Canvas)
	for _, placed in self.blocks do
		local tile = Vars.world:tile(placed.x, placed.y)
		assert(tile.build ~= nil, `{placed.block} at {placed.x},{placed.y} isn't there`)
		assert(tile.build.block.size == Canvas.size(placed.block), `{placed.block}'s size`)
	end
	for _, one in self.finishing do
		one.finish(Vars.world:tile(one.placed.x, one.placed.y).build)
	end
end

-- How many of the buildings stand.
function Canvas.standing(self: Canvas): number
	local count = 0
	for _, placed in self.blocks do
		local build = Vars.world:tile(placed.x, placed.y).build
		if build ~= nil and build.block.name == placed.block then
			count += 1
		end
	end
	return count
end

return Canvas
