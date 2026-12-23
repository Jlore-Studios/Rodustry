--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, links, both configs and PowerNodeBuild; no rendering, Placement or bar contents.

-- Joins power graphs with laser links, up to maxNodes of them inside laserRange: placed
-- nodes link themselves, and a tap links or unlinks by hand.
--
-- The translation: the protected statics returnInt, graphs and maxRange are module fields,
-- as statics are. Integer.class and Point2[].class, the config keys, are Block.INTEGER and
-- Block.POINT2_ARRAY (Block's header). makePowerBalance and makeBatteryBalance, upstream's
-- statics, are module functions handing back the bar function Block stores, as Turret's bars
-- are; BeamNode's setBars uses them too.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - changePlacementPath, which is Placement's.
--   - Rendering: drawPlace, drawLaser (both forms, one function), setupColor,
--     drawPlanConfigTop (and the private statics it searches plans with) and the building's
--     draws. UI: the bars' contents error, as every bar's do.
--     The laser regions stay nil, as every block's do.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Edges = require("../../Edges")
local Env = require("../../meta/Env")
local Intersector = require("../../../arc/math/geom/Intersector")
local IntSeq = require("../../../arc/struct/IntSeq")
local Layer = require("../../../graphics/Layer")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local ObjectSet = require("../../../arc/struct/ObjectSet")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local PowerBlock = require("./PowerBlock")
local PowerGraph = require("./PowerGraph")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Structs = require("../../../arc/util/Structs")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")
local World = require("../../../core/World")

local f32 = Num.f32

local PowerNode = setmetatable({}, PowerBlock)
PowerNode.__index = PowerNode

export type PowerNode = any

PowerNode.returnInt = 0
PowerNode.graphs = ObjectSet.new()
-- The maximum range of all power nodes on the map
PowerNode.maxRange = 0

local function notPorted(what: string): never
	error(`PowerNode: not yet ported ({what})`, 3)
end

function PowerNode.construct(self: PowerNode, name: string)
	PowerBlock.construct(self, name)
	self.laser = nil
	self.laserEnd = nil
	self.laserRange = 6
	self.maxNodes = 3
	self.autolink = true
	self.drawRange = true
	self.sameBlockConnection = false
	self.laserScale = f32(0.25)
	self.useLod = true
	self.powerLayer = Layer.power
	self.laserColor1 = Color.white
	self.laserColor2 = Pal.powerLight

	self.configurable = true
	self.ignoreResizeConfig = true
	self.consumesPower = false
	self.outputsPower = false
	self.canOverdrive = false
	self.swapDiagonalPlacement = true
	self.schematicPriority = -10
	self.drawDisabled = false
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.destructible = true
	self.delayLandingConfig = true
	self.drawCached = true

	--nodes do not even need to update
	self.update = false

	self:config(Block.INTEGER, function(entity: any, value: any)
		local power = entity.power
		local other = Vars.world:build(value)
		local contains = power.links:contains(value)
		local valid = other ~= nil and other.power ~= nil

		if contains then
			--unlink
			power.links:removeValue(value)
			if valid then
				other.power.links:removeValue(entity:pos())
			end

			local newgraph = PowerGraph.new()

			--reflow from this point, covering all tiles on this side
			newgraph:reflow(entity)

			newgraph:update()

			if valid and other.power.graph ~= newgraph then
				--create new graph for other end
				local og = PowerGraph.new()
				--reflow from other end
				og:reflow(other)

				og:update()
			end
		elseif self:linkValid(entity, other) and valid and power.links.size < self.maxNodes then
			power.links:addUnique(other:pos())

			if other.team == entity.team then
				other.power.links:addUnique(entity:pos())
			end

			power.graph:addGraph(other.power.graph)
		end
	end)

	self:config(Block.POINT2_ARRAY, function(tile: any, value: any)
		local old = IntSeq.new(tile.power.links)
		local link = self.configurations:get(Block.INTEGER)

		--clear old
		for i = 0, old.size - 1 do
			link(tile, old:get(i))
		end

		--set new
		for _, p in value do
			link(tile, Point2.pack(p.x + tile:tileX(), p.y + tile:tileY()))
		end
	end)
end

function PowerNode.new(name: string): PowerNode
	local self = setmetatable({}, PowerNode)
	PowerNode.construct(self, name)
	return self
end

function PowerNode.setBars(self: PowerNode)
	Block.setBars(self)
	self:addBar("power", PowerNode.makePowerBalance())
	self:addBar("batteries", PowerNode.makeBatteryBalance())

	self:addBar("connections", function(_entity: any): any
		return notPorted("UI")
	end)
end

function PowerNode.makePowerBalance(): (any) -> any
	return function(_entity: any): any
		return notPorted("UI")
	end
end

function PowerNode.makeBatteryBalance(): (any) -> any
	return function(_entity: any): any
		return notPorted("UI")
	end
end

function PowerNode.setStats(self: PowerNode)
	Block.setStats(self)

	self.stats:add(Stat.powerRange, self.laserRange, StatUnit.blocks)
	self.stats:add(Stat.powerConnections, self.maxNodes, StatUnit.none)
end

function PowerNode.init(self: PowerNode)
	Block.init(self)

	self.clipSize = Num.max(self.clipSize, f32(self.laserRange * Vars.tilesize))
end

function PowerNode.drawPlace(_self: PowerNode, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function PowerNode.changePlacementPath(_self: PowerNode, _points: any, _rotation: number)
	notPorted("Placement")
end

function PowerNode.setupColor(_self: PowerNode, _satisfaction: number)
	notPorted("rendering")
end

-- drawLaser(x1, y1, x2, y2, size1, size2) and the same with a light flag.
function PowerNode.drawLaser(
	_self: PowerNode,
	_x1: number,
	_y1: number,
	_x2: number,
	_y2: number,
	_size1: number,
	_size2: number,
	_light: boolean?
)
	notPorted("rendering")
end

-- The overlaps family: (srcx, srcy, other, otherBlock, range), (srcx, srcy, other, range),
-- (src, other, range) for buildings or tiles, and the public (src, other) at laserRange.
function PowerNode.overlaps(self: PowerNode, a: any, b: any, c: any?, d: any?, e: any?): boolean
	if e ~= nil then
		-- (srcx, srcy, other, otherBlock, range)
		local other, otherBlock = c :: any, d :: any
		return Intersector.overlaps(
			Tmp.cr1:set(a, b, e),
			Tmp.r1:setCentered(
				f32(other:worldx() + otherBlock.offset),
				f32(other:worldy() + otherBlock.offset),
				otherBlock.size * Vars.tilesize,
				otherBlock.size * Vars.tilesize
			)
		)
	elseif d ~= nil then
		-- (srcx, srcy, other, range)
		return Intersector.overlaps(Tmp.cr1:set(a, b, d), (c :: any):getHitbox(Tmp.r1))
	elseif c ~= nil then
		if a.tile ~= nil then
			-- (src, other, range), of buildings
			return self:overlaps(a.x, a.y, b.tile, c)
		end
		-- (src, other, range), of tiles
		return self:overlaps(a:drawx(), a:drawy(), b, c)
	end
	-- (src, other), of tiles
	if a == nil or b == nil then
		return true
	end
	return Intersector.overlaps(
		Tmp.cr1:set(f32(a:worldx() + self.offset), f32(a:worldy() + self.offset), f32(self.laserRange * Vars.tilesize)),
		Tmp.r1
			:setSize(self.size * Vars.tilesize)
			:setCenter(f32(b:worldx() + self.offset), f32(b:worldy() + self.offset))
	)
end

-- Whether a building of the given size at a tile would touch other.
local function adjacent(tile: any, size: number, other: any): boolean
	return Structs.containsBoolf(Edges.getEdges(size), function(p: any): boolean
		local t = Vars.world:tile(tile.x + p.x, tile.y + p.y)
		return t ~= nil and t.build == other
	end)
end

-- Upstream's sort of the found buildings: nodes first, then the closest.
local function sortLinks(tile: any)
	Block.tempBuilds:sort(function(a: any, b: any): number
		local an, bn = PowerNode.instanceOf(a.block), PowerNode.instanceOf(b.block)
		if an ~= bn then
			return if an then -1 else 1
		end
		return Obj.compareTo(a:dst2(tile), b:dst2(tile)) -- Float.compare
	end)
end

function PowerNode.getPotentialLinks(self: PowerNode, tile: any, team: any, others: (any) -> ())
	if not self.autolink then
		return
	end

	local graphs, tempBuilds = PowerNode.graphs, Block.tempBuilds
	local worldRange = f32(self.laserRange * Vars.tilesize)

	local function valid(other: any): boolean
		return other ~= nil
			and other.tile ~= tile
			and other.block.connectedPower
			and other.power ~= nil
			and (other.block.outputsPower or other.block.consumesPower or PowerNode.instanceOf(other.block))
			and self:overlaps(
				f32(tile.x * Vars.tilesize + self.offset),
				f32(tile.y * Vars.tilesize + self.offset),
				other.tile,
				worldRange
			)
			and other.team == team
			and not graphs:contains(other.power.graph)
			and not PowerNode.insulated(tile, other.tile)
			and not (PowerNode.PowerNodeBuild.instanceOf(other) and other.power.links.size >= other.block.maxNodes)
			--do not link to adjacent buildings
			and not adjacent(tile, self.size, other)
	end

	tempBuilds:clear()
	graphs:clear()

	--add conducting graphs to prevent double link
	for _, p in Edges.getEdges(self.size) do
		local other = tile:nearby(p)
		if other ~= nil and other:team() == team and other.build ~= nil and other.build.power ~= nil then
			graphs:add(other.build.power.graph)
		end
	end

	if tile.build ~= nil and tile.build.power ~= nil then
		graphs:add(tile.build.power.graph)
	end

	local tree = team:data().buildingTree
	if tree ~= nil then
		tree:intersect(
			f32(tile:worldx() - worldRange),
			f32(tile:worldy() - worldRange),
			f32(worldRange * 2),
			f32(worldRange * 2),
			function(build: any)
				if valid(build) and not tempBuilds:contains(build) then
					tempBuilds:add(build)
				end
			end
		)
	end

	sortLinks(tile)

	PowerNode.returnInt = 0

	tempBuilds:each(valid, function(t: any)
		local count = PowerNode.returnInt
		PowerNode.returnInt += 1
		if count < self.maxNodes then
			graphs:add(t.power.graph)
			others(t)
		end
	end)
end

--TODO code duplication w/ method above?
-- Iterates through linked nodes of a block at a tile. All returned buildings are power nodes.
function PowerNode.getNodeLinks(tile: any, block: any, team: any, others: (any) -> ())
	local graphs, tempBuilds = PowerNode.graphs, Block.tempBuilds

	local function valid(other: any): boolean
		if other == nil or other.tile == tile or not PowerNode.instanceOf(other.block) then
			return false
		end
		local node = other.block
		return node.autolink
			and other.power.links.size < node.maxNodes
			and node:overlaps(other.x, other.y, tile, block, f32(node.laserRange * Vars.tilesize))
			and other.team == team
			and not graphs:contains(other.power.graph)
			and not PowerNode.insulated(tile, other.tile)
			--do not link to adjacent buildings
			and not adjacent(tile, block.size, other)
	end

	tempBuilds:clear()
	graphs:clear()

	--add conducting graphs to prevent double link
	for _, p in Edges.getEdges(block.size) do
		local other = tile:nearby(p)
		if
			other ~= nil
			and other:team() == team
			and other.build ~= nil
			and other.build.power ~= nil
			and not (
				block.consumesPower
				and other:block().consumesPower
				and not block.outputsPower
				and not other:block().outputsPower
			)
		then
			graphs:add(other.build.power.graph)
		end
	end

	if tile.build ~= nil and tile.build.power ~= nil then
		graphs:add(tile.build.power.graph)
	end

	local rangeWorld = f32(PowerNode.maxRange * Vars.tilesize)
	local tree = team:data().buildingTree
	if tree ~= nil then
		tree:intersect(
			f32(tile:worldx() - rangeWorld),
			f32(tile:worldy() - rangeWorld),
			f32(rangeWorld * 2),
			f32(rangeWorld * 2),
			function(build: any)
				if valid(build) and not tempBuilds:contains(build) then
					tempBuilds:add(build)
				end
			end
		)
	end

	sortLinks(tile)

	tempBuilds:each(valid, function(t: any)
		graphs:add(t.power.graph)
		others(t)
	end)
end

function PowerNode.drawPlanConfigTop(_self: PowerNode, _plan: any, _list: any)
	notPorted("rendering")
end

function PowerNode.planConfigClipSize(self: PowerNode): number
	return f32(f32(f32(self.laserRange * Vars.tilesize) * 2) + self.size * Vars.tilesize)
end

-- linkValid(tile, link) and linkValid(tile, link, checkMaxNodes).
function PowerNode.linkValid(self: PowerNode, tile: any, link: any, checkMaxNodes: boolean?): boolean
	if
		tile == link
		or link == nil
		or not link.block.hasPower
		or not link.block.connectedPower
		or tile.team ~= link.team
		or (self.sameBlockConnection and tile.block ~= link.block)
	then
		return false
	end

	local node = if PowerNode.instanceOf(link.block) then link.block else nil
	if
		self:overlaps(tile, link, f32(self.laserRange * Vars.tilesize))
		or (node ~= nil and self:overlaps(link, tile, f32(node.laserRange * Vars.tilesize)))
	then
		if checkMaxNodes ~= false and node ~= nil then
			return link.power.links.size < node.maxNodes or link.power.links:contains(tile:pos())
		end
		return true
	end
	return false
end

-- insulated(tile, other), insulated(building, other) and insulated(x, y, x2, y2).
function PowerNode.insulated(a: any, b: any, c: any?, d: any?): boolean
	if c == nil then
		if a.tile ~= nil then
			return PowerNode.insulated(a:tileX(), a:tileY(), b:tileX(), b:tileY())
		end
		return PowerNode.insulated(a.x, a.y, b.x, b.y)
	end
	return World.raycast(a, b, c :: any, d :: any, function(wx: number, wy: number): boolean
		local tile = Vars.world:build(wx, wy)
		return tile ~= nil and tile:isInsulated()
	end)
end

-- Upstream's inner class PowerNodeBuild. A building's block is its outer instance, so what
-- upstream reads off the enclosing PowerNode is read off self.block here.
local PowerNodeBuild: any = setmetatable({}, Building)
PowerNodeBuild.__index = PowerNodeBuild
PowerNode.PowerNodeBuild = PowerNodeBuild

function PowerNodeBuild.new(): any
	return setmetatable(Building.new() :: any, PowerNodeBuild)
end

-- Called when one is placed/loaded in the world
function PowerNodeBuild.created(self: any)
	if self.block.autolink and self.block.laserRange > PowerNode.maxRange then
		PowerNode.maxRange = self.block.laserRange
	end

	Building.created(self)
end

function PowerNodeBuild.placed(self: any)
	-- Upstream also returns on a client: the core only runs on the server (Logic.luau says the same).
	if self.power.links.size > 0 then
		return
	end

	self.block:getPotentialLinks(self.tile, self.team, function(other: any)
		if not self.power.links:contains(other:pos()) then
			self:configureAny(other:pos())
		end
	end)

	Building.placed(self)
end

function PowerNodeBuild.dropped(self: any)
	self.power.links:clear()
	self:updatePowerGraph()
end

function PowerNodeBuild.onConfigureBuildTapped(self: any, other: any): boolean
	if self.block:linkValid(self, other) then
		self:configure(other:pos())
		return false
	end

	if self == other then --double tapped
		if other.power.links.size == 0 then --find links
			local points: { any } = {}
			self.block:getPotentialLinks(self.tile, self.team, function(link: any)
				if not PowerNode.insulated(self, link) and #points < self.block.maxNodes then
					table.insert(points, Point2.new(link:tileX() - self.tile.x, link:tileY() - self.tile.y))
				end
			end)
			self:configure(points)
		else --clear links
			self:configure({})
		end
		self:deselect()
		return false
	end

	return true
end

function PowerNodeBuild.drawSelect(_self: any)
	notPorted("rendering")
end

function PowerNodeBuild.drawConfigure(_self: any)
	notPorted("rendering")
end

function PowerNodeBuild.drawCached(_self: any)
	notPorted("rendering")
end

function PowerNodeBuild.draw(_self: any)
	notPorted("rendering")
end

function PowerNodeBuild.linked(self: any, other: any): boolean
	return self.power.links:contains(other:pos())
end

function PowerNodeBuild.config(self: any): any
	local out: { any } = {}
	for i = 0, self.power.links.size - 1 do
		out[i + 1] = Point2.unpack(self.power.links:get(i)):sub(self.tile.x, self.tile.y)
	end
	return out
end

-- Whether x is a PowerNodeBuild, or of a class that extends it.
function PowerNodeBuild.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerNodeBuild then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Whether x is a PowerNode: its class, or a superclass of its class, is PowerNode.
function PowerNode.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerNode then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerNode
