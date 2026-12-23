--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/BeamNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, links and BeamNodeBuild; no bar contents.

-- Erekir's node: it shoots a beam down each row and column to the first powered block in
-- range, and relinks whenever the world changes. PowerNodes are invisible to it.
--
-- The translation: the private static maxRange, the preview bound getNodeLinks searches
-- within, is a module field, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - UI: setBars stores PowerNode's balance bars, their contents error.
local Block = require("../../Block")
local BlockStatus = require("../../meta/BlockStatus")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PowerBlock = require("./PowerBlock")
local PowerGraph = require("./PowerGraph")
local PowerNode = require("./PowerNode")
local Renderer = require("../../../core/Renderer")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Team = require("../../../game/Team")
local Tile = require("../../Tile")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BeamNode = setmetatable({}, PowerBlock)
BeamNode.__index = BeamNode

export type BeamNode = any

--maximum expected range of any beam node; used for previews
BeamNode.maxRange = 30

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

function BeamNode.drawPlace(self: BeamNode, x: number, y: number, _rotation: number, _valid: boolean)
	local tilesize, range, size = Vars.tilesize, self.range, self.size
	for i = 0, 3 do
		local maxLen = range + Num.idiv(size, 2)
		local dest: any = nil
		local dir = Geometry.d4(i)
		local dx, dy = dir.x, dir.y
		local offset = Num.idiv(size, 2)
		for j = 1 + offset, range + offset do
			local other = Vars.world:build(x + j * dir.x, y + j * dir.y)

			--hit insulated wall
			if other ~= nil and other:isInsulated() then
				break
			end

			if
				other ~= nil
				and other.block.hasPower
				and other.team == Vars.player:team()
				and not PowerNode.instanceOf(other.block)
			then
				maxLen = j
				dest = other
				break
			end
		end

		Drawf.dashLine(
			Pal.placing,
			x * tilesize + dx * (tilesize * size / 2 + 2),
			y * tilesize + dy * (tilesize * size / 2 + 2),
			x * tilesize + dx * maxLen * tilesize,
			y * tilesize + dy * maxLen * tilesize
		)

		if dest ~= nil then
			Drawf.square(dest.x, dest.y, dest.block.size * tilesize / 2 + 2.5, 0)
		end
	end
end

function BeamNode.changePlacementPath(self: BeamNode, points: any, rotation: number, diagonal: boolean?)
	if not diagonal then
		-- On first use: Placement needs the blocks.
		local Placement = (require :: any)("../../../input/Placement")
		Placement.calculateNodes(points, self, rotation, function(point: any, other: any): boolean
			return math.max(math.abs(point.x - other.x), math.abs(point.y - other.y)) <= self.range + self.size - 1
		end)
	end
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
			return Building.instanceOf(b, BeamNode.BeamNodeBuild) and b:couldConnect((i + 2) % 4, block, tile.x, tile.y)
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
	self: BeamNode,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	size1: number,
	size2: number
)
	local tilesize, size = Vars.tilesize, self.size
	local w = self.laserWidth
	local dst = Num.max(math.abs(x1 - x2), math.abs(y2 - y1)) / tilesize
	local sizeOff = dst * tilesize - (size1 + size2) * tilesize / 2

	--don't draw lasers for adjacent blocks
	if dst > 1 + Num.idiv(size, 2) then
		local point = Geometry.d4((Tile :: any).relativeTo(x1, y1, x2, y2))
		local poff = tilesize / 2
		Drawf.laser(
			self.laser,
			self.laserEnd,
			x1 + poff * size * point.x,
			y1 + poff * size * point.y,
			x1 + (poff * size + sizeOff) * point.x,
			y1 + (poff * size + sizeOff) * point.y,
			w
		)
	end
end

-- Upstream's inner class BeamNodeBuild. links and dests are arrays of four, one per direction,
-- with nil where Java holds null: index them from 1 to 4, and never by their length.
local BeamNodeBuild: any = setmetatable({}, Building)
BeamNodeBuild.__index = BeamNodeBuild
BeamNode.BeamNodeBuild = BeamNodeBuild
BeamNode.buildClass = BeamNodeBuild

function BeamNodeBuild.construct(self: any, block: any)
	Building.construct(self, block)
	--current links in cardinal directions
	self.links = {} :: { [number]: any }
	self.dests = {} :: { [number]: any }
	self.lastChange = -2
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

function BeamNodeBuild.draw(self: any)
	Building.draw(self)

	if Mathf.zero(Renderer.laserOpacity) or self.team == Team.derelict then
		return
	end

	local block, tile = self.block, self.tile
	local size, range = block.size, block.range
	Draw.z(Layer.power)
	Draw.color(
		block.laserColor1,
		block.laserColor2,
		f32(f32(f32(1 - self.power.graph:getSatisfaction()) * f32(0.86)) + Mathf.absin(3, f32(0.1)))
	)
	Draw.alpha(Renderer.laserOpacity)
	local w = f32(block.laserWidth + Mathf.absin(block.pulseScl, block.pulseMag))

	for i = 1, 4 do
		local dest, link = self.dests[i], self.links[i]
		if dest == nil or not link.wasVisible then
			continue
		end
		local node = if BeamNode.instanceOf(link.block) then link.block else nil
		if
			node == nil
			or (link:tileX() ~= self:tileX() and link:tileY() ~= self:tileY())
			or (link.id > self.id and range >= node.range)
			or range > node.range
		then
			local dst = math.max(math.abs(dest.x - tile.x), math.abs(dest.y - tile.y))
			--don't draw lasers for adjacent blocks
			if dst > 1 + Num.idiv(size, 2) then
				local point = Geometry.d4(i - 1)
				local poff = Vars.tilesize / 2
				Drawf.laser(
					block.laser,
					block.laserEnd,
					self.x + poff * size * point.x,
					self.y + poff * size * point.y,
					dest:worldx() - poff * point.x,
					dest:worldy() - poff * point.y,
					w
				)
			end
		end
	end

	Draw.reset()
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
