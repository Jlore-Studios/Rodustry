--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: statics are module fields, and drawLaser's two forms one, and a client keeps a node's lasers (view/Lasers).

-- Joins power graphs with laser links, up to maxNodes of them inside laserRange: placed
-- nodes link themselves, and a tap links or unlinks by hand.
--
-- The translation: the protected statics returnInt, graphs and maxRange are module fields,
-- as statics are. Integer.class and Point2[].class, the config keys, are Block.INTEGER and
-- Block.POINT2_ARRAY (Block's header). makePowerBalance and makeBatteryBalance, upstream's
-- statics, are module functions handing back the bar function Block stores, as Turret's bars
-- are; BeamNode's setBars uses them too. drawLaser's two forms are one function, with light true by default.
local Angles = require("../../../arc/math/Angles")
local Bar = require("../../../ui/Bar")
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Idle = require("../../../entities/Idle")
local Edges = require("../../Edges")
local Env = require("../../meta/Env")
local Intersector = require("../../../arc/math/geom/Intersector")
local IntSeq = require("../../../arc/struct/IntSeq")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Lod = require("../../../graphics/Lod")
local Mathf = require("../../../arc/math/Mathf")
local JavaArray = require("../../../java/JavaArray")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local ObjectSet = require("../../../arc/struct/ObjectSet")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local PowerBlock = require("./PowerBlock")
local PowerGraph = require("./PowerGraph")
local Renderer = require("../../../core/Renderer")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Structs = require("../../../arc/util/Structs")
local Team = require("../../../game/Team")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local UI = require("../../../core/UI")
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
		Idle.relinked(entity)
		local valid = other ~= nil and other.power ~= nil

		if contains then
			--unlink
			power.links:removeValue(value)
			if valid then
				other.power.links:removeValue(entity:pos())
				Idle.relinked(other)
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
				Idle.relinked(other)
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

	self:addBar("connections", function(entity: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.powerlines", { entity.power.links.size, self.maxNodes })
		end, function(): any
			return Pal.items
		end, function(): number
			return f32(entity.power.links.size / self.maxNodes)
		end)
	end)
end

-- Java's cast of a float to a long.
local function toLong(x: number): number
	if x ~= x then
		return 0
	end
	return math.clamp(if x < 0 then math.ceil(x) else math.floor(x), -0x8000000000000000, 0x8000000000000000)
end

function PowerNode.makePowerBalance(): (any) -> any
	return function(entity: any): any
		return Bar.new(function(): string
			local balance = entity.power.graph:getPowerBalance()
			return Core.bundle:format("bar.powerbalance", {
				(if balance >= 0 then "+" else "") .. UI.formatAmount(toLong(f32(balance * 60))),
			})
		end, function(): any
			return Pal.powerBar
		end, function(): number
			local graph = entity.power.graph
			return Mathf.clamp(f32(graph:getLastPowerProduced() / graph:getLastPowerNeeded()))
		end)
	end
end

function PowerNode.makeBatteryBalance(): (any) -> any
	return function(entity: any): any
		return Bar.new(function(): string
			local graph = entity.power.graph
			return Core.bundle:format("bar.powerstored", {
				UI.formatAmount(toLong(graph:getLastPowerStored())),
				UI.formatAmount(toLong(graph:getLastCapacity())),
			})
		end, function(): any
			return Pal.powerBar
		end, function(): number
			local graph = entity.power.graph
			return Mathf.clamp(f32(graph:getLastPowerStored() / graph:getLastCapacity()))
		end)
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

function PowerNode.drawPlace(self: PowerNode, x: number, y: number, _rotation: number, _valid: boolean)
	local tile = Vars.world:tile(x, y)

	if tile == nil or not self.autolink then
		return
	end

	local tilesize = Vars.tilesize
	local px, py = f32(x * tilesize + self.offset), f32(y * tilesize + self.offset)
	Lines.stroke(1)
	Draw.color(Pal.placing)
	Drawf.circles(px, py, self.laserRange * tilesize)

	self:getPotentialLinks(tile, Vars.player.team, function(other: any)
		Draw.color(self.laserColor1, f32(Renderer.laserOpacity * 0.5))
		self:drawLaser(px, py, other.x, other.y, self.size, other.block.size)

		Drawf.square(other.x, other.y, other.block.size * tilesize / 2 + 2, Pal.place)
	end)

	Draw.reset()
end

function PowerNode.changePlacementPath(self: PowerNode, points: any, rotation: number, _diagonalOn: boolean?)
	-- On first use: Placement needs the blocks.
	local Placement = (require :: any)("../../../input/Placement")
	Placement.calculateNodes(points, self, rotation, function(point: any, other: any): boolean
		return self:overlaps(Vars.world:tile(point.x, point.y), Vars.world:tile(other.x, other.y))
	end)
end

function PowerNode.setupColor(self: PowerNode, satisfaction: number)
	Draw.color(
		Tmp.c1
			:set(self.laserColor1)
			:lerp(self.laserColor2, f32(f32(f32(1 - satisfaction) * f32(0.86)) + Mathf.absin(3, f32(0.1))))
			:aFloat(f32(Renderer.laserOpacity * (if self.useLod then Lod.alpha2 else 1)))
	)
end

-- drawLaser(x1, y1, x2, y2, size1, size2) and the same with a light flag.
function PowerNode.drawLaser(
	self: PowerNode,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	size1: number,
	size2: number,
	light: boolean?
)
	local angle1 = Angles.angle(x1, y1, x2, y2)
	local vx, vy = Mathf.cosDeg(angle1), Mathf.sinDeg(angle1)
	local len1, len2 = size1 * Vars.tilesize / 2 - 1.5, size2 * Vars.tilesize / 2 - 1.5

	Drawf.laser(
		self.laser,
		self.laserEnd,
		self.laserEnd,
		f32(x1 + f32(vx * len1)),
		f32(y1 + f32(vy * len1)),
		f32(x2 - f32(vx * len2)),
		f32(y2 - f32(vy * len2)),
		self.laserScale,
		light ~= false,
		self.useLod
	)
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
			and not (Building.instanceOf(other, PowerNode.PowerNodeBuild) and other.power.links.size >= other.block.maxNodes)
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

local currentFindX, currentFindY = 0, 0
local currentPlan: any = nil
local function planFinder(other: any): boolean
	local block = other.block
	if block == nil then
		return false
	end
	local before, after = Num.idiv(block.size - 1, 2), Num.idiv(block.size, 2)
	return currentFindX >= other.x - before
		and currentFindY >= other.y - before
		and currentFindX <= other.x + after
		and currentFindY <= other.y + after
		and other ~= currentPlan
		and block.hasPower
end

-- config instanceof Point2[]: an array of points, or a bare empty one. One read from a save or a schematic says its type.
local function isPoints(config: any): boolean
	return type(config) == "table"
		and ((getmetatable(config) == nil and next(config) == nil) or JavaArray.kind(config) == "Point2")
end

function PowerNode.drawPlanConfigTop(self: PowerNode, plan: any, list: any)
	if isPoints(plan.config) then
		self:setupColor(1)
		for _, point in plan.config do
			currentFindX = plan.x + point.x
			currentFindY = plan.y + point.y
			currentPlan = plan

			local otherReq = Block.findPlan(list, currentFindX, currentFindY, planFinder)

			if otherReq == nil or otherReq.block == nil then
				continue
			end

			self:drawLaser(
				plan:drawx(),
				plan:drawy(),
				otherReq:drawx(),
				otherReq:drawy(),
				self.size,
				otherReq.block.size,
				false
			)
		end
		Draw.color()
	end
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
PowerNode.buildClass = PowerNodeBuild

-- Called when one is placed/loaded in the world
function PowerNodeBuild.created(self: any)
	if self.block.autolink and self.block.laserRange > PowerNode.maxRange then
		PowerNode.maxRange = self.block.laserRange
	end

	Building.created(self)
end

function PowerNodeBuild.placed(self: any)
	if (Vars :: any).net:client() or self.power.links.size > 0 then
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
			local points = JavaArray.of("Point2", {})
			self.block:getPotentialLinks(self.tile, self.team, function(link: any)
				if not PowerNode.insulated(self, link) and #points < self.block.maxNodes then
					table.insert(points, Point2.new(link:tileX() - self.tile.x, link:tileY() - self.tile.y))
				end
			end)
			self:configure(points)
		else --clear links
			self:configure(JavaArray.of("Point2", {}))
		end
		self:deselect()
		return false
	end

	return true
end

function PowerNodeBuild.drawSelect(self: any)
	Building.drawSelect(self)

	if not self.block.drawRange then
		return
	end

	Lines.stroke(1)

	Draw.color(Pal.accent)
	Drawf.circles(self.x, self.y, self.block.laserRange * Vars.tilesize)
	Draw.reset()
end

function PowerNodeBuild.drawConfigure(self: any)
	local block, tilesize = self.block, Vars.tilesize
	Drawf.circles(self.x, self.y, self.tile:block().size * tilesize / 2 + 1 + Mathf.absin(Time.time, 4, 1))

	if block.drawRange then
		Drawf.circles(self.x, self.y, block.laserRange * tilesize)

		local tile, range = self.tile, block.laserRange
		for x = Num.toInt(tile.x - range - 2), math.floor(tile.x + range + 2) do
			for y = Num.toInt(tile.y - range - 2), math.floor(tile.y + range + 2) do
				local link = Vars.world:build(x, y)

				if link ~= self and block:linkValid(self, link, false) then
					local linked = self:linked(link)

					if linked then
						Drawf.square(link.x, link.y, link.block.size * tilesize / 2 + 1, Pal.place)
					end
				end
			end
		end

		Draw.reset()
	else
		local links = self.power.links
		for i = 0, links.size - 1 do
			local link = Vars.world:build(links:get(i))
			if link ~= nil and block:linkValid(self, link, false) then
				Drawf.square(link.x, link.y, link.block.size * tilesize / 2 + 1, Pal.place)
			end
		end
	end
end

function PowerNodeBuild.drawCached(self: any)
	Building.draw(self)
end

function PowerNodeBuild.draw(self: any)
	if Mathf.zero(Renderer.laserOpacity) or self:isPayload() or self.team == Team.derelict then
		return
	end

	-- A client that shows pictures keeps them (view/Lasers).
	local lasers = Core.batch.lasers
	if lasers ~= nil and lasers:again(Core.batch, self) then
		return
	end

	local block = self.block
	Draw.z(block.powerLayer)
	block:setupColor(self.power.graph:getSatisfaction())

	for i = 0, self.power.links.size - 1 do
		local link = Vars.world:build(self.power.links:get(i))

		if not block:linkValid(self, link) then
			continue
		end

		if PowerNode.instanceOf(link.block) and link.id >= self.id then
			continue
		end

		block:drawLaser(self.x, self.y, link.x, link.y, block.size, link.block.size)
	end

	if lasers ~= nil then
		lasers:take(Core.batch)
	end
	Draw.reset()
end

function PowerNodeBuild.linked(self: any, other: any): boolean
	return self.power.links:contains(other:pos())
end

function PowerNodeBuild.config(self: any): any
	local out: { any } = {}
	for i = 0, self.power.links.size - 1 do
		out[i + 1] = Point2.unpack(self.power.links:get(i)):sub(self.tile.x, self.tile.y)
	end
	return JavaArray.of("Point2", out)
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
