--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/BeamNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, links and BeamNodeBuild; no rendering, Placement or bar contents.

-- Erekir's node: it shoots a beam down each row and column to the first powered block in
-- range, and relinks whenever the world changes. PowerNodes are invisible to it.
--
-- The translation: the private static maxRange, the preview bound getNodeLinks searches
-- within, is a module field, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: drawPlace, drawLaser and the building's draw; changePlacementPath, which is Placement's.
--     UI: setBars stores PowerNode's balance bars, their contents error.
--     The beam regions stay nil, as every block's do.
local Block = require("../../Block")
local BlockStatus = require("../../meta/BlockStatus")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Num = require("../../../java/Num")
local PowerBlock = require("./PowerBlock")
local PowerGraph = require("./PowerGraph")
local PowerNode = require("./PowerNode")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BeamNode = setmetatable({}, PowerBlock)
BeamNode.__index = BeamNode

export type BeamNode = any

--maximum expected range of any beam node; used for previews
BeamNode.maxRange = 30

local function notPorted(what: string): never
	error(`BeamNode: not yet ported ({what})`, 3)
end

function BeamNode.construct(self: BeamNode, name: string)
	PowerBlock.construct(self, name)
	self.range = 5

	self.laser = nil
	self.laserEnd = nil

	self.laserColor1 = Color.white
	self.laserColor2 = Color.valueOf("ffd9c2")
	self.pulseScl = 7
	self.pulseMag = f32(0.05)
	self.laserWidth = f32(0.4)

	self.consumesPower = false
	self.outputsPower = false
	self.drawDisabled = false
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.allowDiagonal = false
	self.underBullets = true
	self.priority = TargetPriority.transport
end

function BeamNode.new(name: string): BeamNode
	local self = setmetatable({}, BeamNode)
	BeamNode.construct(self, name)
	return self
end

function BeamNode.setBars(self: BeamNode)
	Block.setBars(self)

	self:addBar("power", PowerNode.makePowerBalance())
	self:addBar("batteries", PowerNode.makeBatteryBalance())
end

function BeamNode.setStats(self: BeamNode)
	Block.setStats(self)

	self.stats:add(Stat.powerRange, self.range, StatUnit.blocks)
end

function BeamNode.init(self: BeamNode)
	Block.init(self)

	self:updateClipRadius(f32((self.range + 1) * Vars.tilesize))
end

function BeamNode.drawPlace(_self: BeamNode, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function BeamNode.changePlacementPath(_self: BeamNode, _points: any, _rotation: number, _diagonalOn: boolean?)
	notPorted("Placement")
end

-- Iterates through linked nodes of a block at a tile. All returned buildings are beam nodes.
function BeamNode.getNodeLinks(tile: any, block: any, team: any, others: (any) -> ())
	local tree = team:data().buildingTree

	if tree == nil then
		return
	end

	local tempBuilds = Block.tempBuilds
	local cx, cy = f32(tile:worldx() + block.offset), f32(tile:worldy() + block.offset)
	local s, r = f32(f32(block.size * Vars.tilesize) / 2), BeamNode.maxRange * Vars.tilesize

	for i = 0, 3 do
		if i == 0 then
			Tmp.r1:set(f32(cx - s), f32(cy - s), r, f32(s * 2))
		elseif i == 1 then
			Tmp.r1:set(f32(cx - s), f32(cy - s), f32(s * 2), r)
		elseif i == 2 then
			Tmp.r1:set(f32(cx + s), f32(cy - s), -r, f32(s * 2)):normalize()
		else
			Tmp.r1:set(f32(cx - s), f32(cy + s), f32(s * 2), -r):normalize()
		end

		tempBuilds:clear()
		tree:intersect(Tmp.r1, tempBuilds)
		local closest = tempBuilds:minFloatf(function(b: any): boolean
			return BeamNode.BeamNodeBuild.instanceOf(b) and b:couldConnect((i + 2) % 4, block, tile.x, tile.y)
		end, function(b: any): number
			return b:dst2(cx, cy)
		end)
		tempBuilds:clear()
		if closest ~= nil then
			others(closest)
		end
	end
end

-- Note that x1 and y1 are expected to be coordinates of the node to draw the beam from.
function BeamNode.drawLaser(
	_self: BeamNode,
	_x1: number,
	_y1: number,
	_x2: number,
	_y2: number,
	_size1: number,
	_size2: number
)
	notPorted("rendering")
end

-- Upstream's inner class BeamNodeBuild. links and dests are arrays of four, one per direction,
-- with nil where Java holds null: index them from 1 to 4, and never by their length.
local BeamNodeBuild: any = setmetatable({}, Building)
BeamNodeBuild.__index = BeamNodeBuild
BeamNode.BeamNodeBuild = BeamNodeBuild

function BeamNodeBuild.new(): any
	local self = setmetatable(Building.new() :: any, BeamNodeBuild)
	--current links in cardinal directions
	self.links = {} :: { [number]: any }
	self.dests = {} :: { [number]: any }
	self.lastChange = -2
	return self
end

-- Whether a beam could theoretically connect with the specified block at a position
function BeamNodeBuild.couldConnect(
	self: any,
	direction: number,
	target: any,
	targetX: number,
	targetY: number
): boolean
	local offset = Num.idiv(-(target.size - 1), 2)
	local minX, minY = targetX + offset, targetY + offset
	local maxX, maxY = targetX + offset + target.size - 1, targetY + offset + target.size - 1
	local dir = Geometry.d4(direction)

	local rangeOffset = Num.idiv(self.block.size, 2)

	--find first block with power in range
	for j = 1 + rangeOffset, self.block.range + rangeOffset do
		local other = Vars.world:tile(self.tile.x + j * dir.x, self.tile.y + j * dir.y)

		if other == nil then
			return false
		end

		--hit insulated wall
		if
			(other.build ~= nil and other.build:isInsulated())
			or (other:block().hasPower and other:block().connectedPower and other:team() == self.team)
		then
			return false
		end

		--within target rectangle
		if other.x >= minX and other.y >= minY and other.x <= maxX and other.y <= maxY then
			return true
		end
	end

	return false
end

function BeamNodeBuild.updateTile(self: any)
	--TODO this block technically does not need to update every frame, perhaps put it in a special list.
	if self.lastChange ~= Vars.world.tileChanges then
		self.lastChange = Vars.world.tileChanges
		self:updateDirections()
	end
end

function BeamNodeBuild.status(self: any): any
	local balance = self.power.graph:getPowerBalance()
	if balance > 0 then
		return BlockStatus.active
	end
	if balance < 0 and self.power.graph:getLastPowerStored() > 0 then
		return BlockStatus.noOutput
	end
	return BlockStatus.noInput
end

function BeamNodeBuild.draw(_self: any)
	notPorted("rendering")
end

function BeamNodeBuild.pickedUp(self: any)
	table.clear(self.links)
	table.clear(self.dests)
end

function BeamNodeBuild.updateDirections(self: any)
	local world = Vars.world
	local links, dests = self.links, self.dests
	for i = 1, 4 do
		local prev = links[i]
		local dir = Geometry.d4(i - 1)
		links[i] = nil
		dests[i] = nil
		local offset = Num.idiv(self.block.size, 2)
		--find first block with power in range
		for j = 1 + offset, self.block.range + offset do
			local other = world:build(self.tile.x + j * dir.x, self.tile.y + j * dir.y)

			--hit insulated wall
			if other ~= nil and other:isInsulated() then
				break
			end

			--power nodes do NOT play nice with beam nodes, do not touch them as that forcefully modifies their links
			if
				other ~= nil
				and other.block.hasPower
				and other.block.connectedPower
				and other.team == self.team
				and not PowerNode.instanceOf(other.block)
			then
				links[i] = other
				dests[i] = world:tile(self.tile.x + j * dir.x, self.tile.y + j * dir.y)
				break
			end
		end

		local next = links[i]

		if next ~= prev then
			--unlinked, disconnect and reflow
			if prev ~= nil and prev:isAdded() then
				prev.power.links:removeValue(self:pos())
				self.power.links:removeValue(prev:pos())

				local newgraph = PowerGraph.new()
				--reflow from this point, covering all tiles on this side
				newgraph:reflow(self)

				if prev.power.graph ~= newgraph then
					--reflow power for other end
					local og = PowerGraph.new()
					og:reflow(prev)
				end
			end

			--linked to a new one, connect graphs
			if next ~= nil then
				self.power.links:addUnique(next:pos())
				next.power.links:addUnique(self:pos())

				self.power.graph:addGraph(next.power.graph)
			end
		end
	end
end

-- Whether x is a BeamNodeBuild, or of a class that extends it.
function BeamNodeBuild.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BeamNodeBuild then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Whether x is a BeamNode: its class, or a superclass of its class, is BeamNode.
function BeamNode.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BeamNode then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BeamNode
