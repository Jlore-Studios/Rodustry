--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitAssembler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: progress and warmup take a Field suffix.

-- Assembles a big unit in the open area in front of it from payload,
-- item and liquid inputs, its drones carrying the parts. Which plan it
-- builds is set by the assembler modules docked around the area, one
-- plan per tier. A plan (AssemblerUnitPlan, upstream's nested class, here
-- UnitAssembler.AssemblerUnitPlan) is its unit, its payload requirements
-- and its optional item and liquid requirements; init makes a
-- content build's plans, the dump's plain values, into these. YeetData, the other nested
-- class, is the target a drone throws an input to.
local Angles = require("../../../arc/math/Angles")
local Bar = require("../../../ui/Bar")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local BlockStatus = require("../../meta/BlockStatus")
local Building = require("../../../entities/Building")
local Call = require("../../../gen/Call")
local Color = require("../../../arc/graphics/Color")
local ConstructBlock = require("../ConstructBlock")
local ConsumeItemDynamic = require("../../consumers/ConsumeItemDynamic")
local ConsumeLiquidsDynamic = require("../../consumers/ConsumeLiquidsDynamic")
local ConsumePayloadDynamic = require("../../consumers/ConsumePayloadDynamic")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EntityProcess = require("../../../entities/EntityProcess")
local EnumSet = require("../../../arc/struct/EnumSet")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fonts = require("../../../ui/Fonts")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Groups = require("../../../gen/Groups")
local Icon = require("../../../gen/Icon")
local IntSeq = require("../../../arc/struct/IntSeq")
local ItemStack = require("../../../type/ItemStack")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local LiquidStack = require("../../../type/LiquidStack")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PayloadBlock = require("../payloads/PayloadBlock")
local PayloadSeq = require("../../../type/PayloadSeq")
local Rules = require("../../../game/Rules")
local Scaling = require("../../../arc/util/Scaling")
local Seq = require("../../../arc/struct/Seq")
local Shaders = require("../../../graphics/Shaders")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatValues = require("../../meta/StatValues")
local Strings = require("../../../arc/util/Strings")
local Structs = require("../../../arc/util/Structs")
local Styles = require("../../../ui/Styles")
local Tile = require("../../Tile")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local TypeIO = require("../../../io/TypeIO")
local UnitAssemblerModule = require("./UnitAssemblerModule")
local UnitPayload = require("../payloads/UnitPayload")
local Units = require("../../../entities/Units")
local UnitTypes = require("../../../content/UnitTypes")
local Vars = require("../../../Vars")

local f32 = Num.f32

local UnitAssembler = setmetatable({}, PayloadBlock)
UnitAssembler.__index = UnitAssembler

export type UnitAssembler = any

local AssemblerUnitPlan = {}
AssemblerUnitPlan.__index = AssemblerUnitPlan
UnitAssembler.AssemblerUnitPlan = AssemblerUnitPlan

export type AssemblerUnitPlan = any

function AssemblerUnitPlan.new(unit: any?, planTime: number?, requirements: any?): AssemblerUnitPlan
	local self = setmetatable({}, AssemblerUnitPlan)
	self.unit = unit
	self.requirements = requirements
	self.itemReq = nil
	self.liquidReq = nil
	self.time = planTime or 0
	return self
end

local YeetData = {}
YeetData.__index = YeetData
UnitAssembler.YeetData = YeetData

export type YeetData = any

function YeetData.new(target: any, item: any): YeetData
	local self = setmetatable({}, YeetData)
	self.target = target
	self.item = item
	return self
end

function UnitAssembler.construct(self: UnitAssembler, name: string)
	PayloadBlock.construct(self, name)
	self.sideRegion1 = nil
	self.sideRegion2 = nil

	self.areaSize = 11
	-- Note: The spawned unit MUST have AssemblerAI as a controller and 'tether' (BuildingTetherComp) as a unit component.
	self.droneType = UnitTypes.assemblyDrone
	self.dronesCreated = 4
	self.droneConstructTime = f32(60 * 4)
	self.capacities = {}

	self.plans = Seq.new(4)

	self.createSound = Sounds.unitCreateBig
	self.createSoundVolume = 1

	self.consPayload = nil
	self.consItem = nil

	self.update = true
	self.solid = true
	self.rotate = true
	self.rotateDraw = false
	self.acceptsPayload = true
	self.hasItems = true
	self.flags = EnumSet.of(BlockFlag.unitAssembler)
	self.regionRotated1 = 1
	self.sync = true
	self.group = BlockGroup.units
	self.commandable = true
	self.quickRotate = false
	self.ambientSound = Sounds.loopUnitBuilding
	self.ambientSoundVolume = f32(0.13)
end

function UnitAssembler.new(name: string): UnitAssembler
	local self = setmetatable({}, UnitAssembler)
	UnitAssembler.construct(self, name)
	return self
end

-- The assembly area, in front of a block at (x, y) facing rotation: a
-- square of areaSize tiles, its centre one combined half-size forward.
function UnitAssembler.getRect(self: UnitAssembler, rect: any, x: number, y: number, rotation: number): any
	rect:setCentered(x, y, self.areaSize * Vars.tilesize)
	local len = f32(Vars.tilesize * (self.areaSize + self.size) / 2)

	rect.x = f32(rect.x + Geometry.d4x(rotation) * len)
	rect.y = f32(rect.y + Geometry.d4y(rotation) * len)

	return rect
end

function UnitAssembler.drawPlace(self: UnitAssembler, x: number, y: number, rotation: number, valid: boolean)
	PayloadBlock.drawPlace(self, x, y, rotation, valid)

	local rect = self:getRect(Tmp.r1, x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset, rotation)

	Drawf.dashRect(if valid then Pal.accent else Pal.remove, rect)
end

function UnitAssembler.canPlaceOn(self: UnitAssembler, tile: any, team: any, rotation: number): boolean
	--overlapping construction areas not allowed unless it s being replaced; grow by a tiny amount so edges can't overlap either.
	local rect = self:getRect(Tmp.r1, f32(tile:worldx() + self.offset), f32(tile:worldy() + self.offset), rotation)
		:grow(f32(0.1))
	return not Vars.indexer:getFlagged(team, BlockFlag.unitAssembler):containsBoolf(function(b: any): boolean
		return b ~= tile.build
			and UnitAssembler.instanceOf(b.block)
			and b.block:getRect(Tmp.r2, b.x, b.y, b.rotation):overlaps(rect)
	end) and not team:data():getBuildings(ConstructBlock.get(self.size)):containsBoolf(function(b: any): boolean
		return b ~= tile.build
			and UnitAssembler.instanceOf(b.current)
			and b.current:getRect(Tmp.r2, b.x, b.y, b.rotation):overlaps(rect)
	end)
end

function UnitAssembler.setBars(self: UnitAssembler)
	PayloadBlock.setBars(self)

	local planLiquids = false
	for i = 0, self.plans.size - 1 do
		local req = self.plans:get(i).liquidReq
		if req ~= nil and #req > 0 then
			for _, stack in req do
				self:addLiquidBar(stack.liquid)
			end
			planLiquids = true
		end
	end

	if planLiquids then
		self:removeBar("liquid")
	end

	self:addBar("progress", function(e: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.progress", { Strings.autoFixed(f32(e.progressField * 100), 0) })
		end, function(): any
			return Pal.ammo
		end, function(): number
			return e.progressField
		end)
	end)

	self:addBar("units", function(e: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.unitcap", {
				Fonts.getUnicodeStr(e:unit().name),
				e.team:data():countType(e:unit()),
				if e:unit().useUnitCap then Units.getStringCap(e.team) else "∞",
			})
		end, function(): any
			return Pal.power
		end, function(): number
			return if e:unit().useUnitCap then f32(e.team:data():countType(e:unit()) / Units.getCap(e.team)) else 1
		end)
	end)
end

function UnitAssembler.drawPlanRegion(self: UnitAssembler, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(
		if plan.rotation >= 2 then self.sideRegion2 else self.sideRegion1,
		plan:drawx(),
		plan:drawy(),
		plan.rotation * 90
	)
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
end

function UnitAssembler.icons(self: UnitAssembler): { any }
	return { self.region, self.sideRegion1, self.topRegion }
end

-- The dump's plans are plain values, and their requirements plain arrays, where upstream's are a Seq.
local function adoptPlans(self: UnitAssembler)
	for i = 0, self.plans.size - 1 do
		local plan = self.plans:get(i)
		if getmetatable(plan) ~= AssemblerUnitPlan then
			local adopted = AssemblerUnitPlan.new(plan.unit, plan.time, Seq.withIterable(plan.requirements))
			adopted.itemReq = plan.itemReq
			adopted.liquidReq = plan.liquidReq
			self.plans:set(i, adopted)
		end
	end
end

function UnitAssembler.init(self: UnitAssembler)
	adoptPlans(self)
	self:updateClipRadius(f32((self.areaSize + 1) * Vars.tilesize))

	self.consPayload = ConsumePayloadDynamic.new(function(build: any): any
		return build:plan().requirements
	end)
	self:consume(self.consPayload)
	self.consItem = ConsumeItemDynamic.new(function(build: any): { any }
		return if build:plan().itemReq ~= nil then build:plan().itemReq else ItemStack.empty
	end)
	self:consume(self.consItem)
	self:consume(ConsumeLiquidsDynamic.new(function(build: any): { any }
		return if build:plan().liquidReq ~= nil then build:plan().liquidReq else LiquidStack.empty
	end))

	PayloadBlock.init(self)

	self:initCapacities()
end

function UnitAssembler.afterPatch(self: UnitAssembler)
	PayloadBlock.afterPatch(self)

	self:initCapacities()
end

function UnitAssembler.initCapacities(self: UnitAssembler)
	self.consumeBuilder:each(function(c: any)
		c.multiplier = function(b: any): number
			return Rules.unitCost(Vars.state.rules, b.team)
		end
	end)

	self.itemCapacity = 10
	self.capacities = table.create(Vars.content:items().size, 0)
	for _, plan in self.plans do
		if plan.itemReq ~= nil then
			for _, stack in plan.itemReq do
				self.capacities[stack.item.id + 1] = math.max(self.capacities[stack.item.id + 1], stack.amount * 2)
				self.itemCapacity = math.max(self.itemCapacity, stack.amount * 2)
			end
		end

		if plan.liquidReq ~= nil then
			for _, stack in plan.liquidReq do
				if stack.liquid.id < #self.liquidFilter then
					self.liquidFilter[stack.liquid.id + 1] = true
				end
			end
		end
	end
end

function UnitAssembler.checkContentArrayCapacity(self: UnitAssembler, items: number, liquids: number)
	PayloadBlock.checkContentArrayCapacity(self, items, liquids)
	if #self.capacities ~= items then
		local copied = table.create(items, 0)
		table.move(self.capacities, 1, math.min(#self.capacities, items), 1, copied)
		self.capacities = copied
	end
end

function UnitAssembler.setStats(self: UnitAssembler)
	PayloadBlock.setStats(self)

	self.stats:add(Stat.output, function(table_: any)
		table_:row()

		for tier, plan in self.plans do
			table_
				:table(Styles.grayPanel, function(t: any)
					if plan.unit:isBanned() then
						t:image(Icon.cancel):color(Pal.remove):size(40):pad(10)
						return
					end

					if plan.unit:unlockedNow() then
						t:image(plan.unit.uiIcon):scaling(Scaling.fit):size(40):pad(10):left():with(function(i: any)
							StatValues.withTooltip(i, plan.unit)
						end)
						t
							:tableCons(function(info: any)
								info:defaults():left()
								info:add(plan.unit.localizedName)
								info:row()
								info
									:add(
										Strings.autoFixed(f32(plan.time / 60), 1)
											.. " "
											.. Core.bundle:get("unit.seconds")
									)
									:color(Color.lightGray)
								if tier > 0 then
									info:row()
									info:add(Stat.moduleTier:localized() .. ": " .. tier):color(Color.lightGray)
								end
							end)
							:left()

						t:tableCons(function(req: any)
							req:add():grow() --it refuses to go to the right unless I do this. please help.

							req:tableCons(function(solid: any)
								local length = 0
								if plan.itemReq ~= nil then
									for _, stack in plan.itemReq do
										if length % 6 == 0 then
											solid:row()
										end
										solid:add(StatValues.stack(stack)):pad(5)
										length += 1
									end
								end

								for _, stack in plan.requirements do
									if length % 6 == 0 then
										solid:row()
									end
									solid:add(StatValues.stack(stack)):pad(5)
									length += 1
								end
							end):right()

							local stacks = plan.liquidReq
							if stacks ~= nil then
								for _, stack in stacks do
									req:row()

									req:add():grow() --another one.

									req:add(StatValues.displayLiquid(stack.liquid, f32(stack.amount * 60), true))
										:right()
								end
							end
						end)
							:grow()
							:pad(10)
					else
						t:image(Icon.lock):color(Pal.darkerGray):size(40):pad(10)
					end
				end)
				:growX()
				:pad(5)
			table_:row()
		end
	end)
end

-- UnitAssemblerBuild: units are its drones, modules the docks bordering its area, and blocks the payloads thrown in so
-- far. progress and warmup are fields that share Building's method names, so they are progressField and warmupField.
local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local UnitAssemblerModuleBuild = UnitAssemblerModule.UnitAssemblerModuleBuild
local UnitAssemblerBuild = setmetatable({}, PayloadBlockBuild)
UnitAssemblerBuild.__index = UnitAssemblerBuild
UnitAssembler.UnitAssemblerBuild = UnitAssemblerBuild
UnitAssembler.buildClass = UnitAssemblerBuild

export type UnitAssemblerBuild = any

local assemblerAIModule: any = nil

-- unit.controller() instanceof AssemblerAI: the drones' AI, the ai lane's.
local function isAssemblerAI(controller: any): boolean
	if assemblerAIModule == nil then
		assemblerAIModule = (require :: any)("../../../ai/types/AssemblerAI")
	end
	local AssemblerAI = assemblerAIModule
	return Building.instanceOf(controller, AssemblerAI)
end

function UnitAssemblerBuild.construct(self: UnitAssemblerBuild, block: any)
	PayloadBlockBuild.construct(self, block)
	self.readUnits = IntSeq.new()
	--holds drone IDs that have been sent, but not synced yet - add to list as soon as possible
	self.whenSyncedUnits = IntSeq.new()

	self.commandPos = nil
	self.units = Seq.new()
	self.modules = Seq.new()
	self.blocks = PayloadSeq.new()
	self.progressField = 0
	self.warmupField = 0
	self.droneWarmup = 0
	self.powerWarmup = 0
	self.sameTypeWarmup = 0
	self.invalidWarmup = 0
	self.currentTier = 0
	self.lastTier = -2
	self.wasOccupied = false

	self.droneProgress = 0
	self.totalDroneProgress = 0
end

-- The middle of the area, in Tmp.v4 as upstream's.
function UnitAssemblerBuild.getUnitSpawn(self: UnitAssemblerBuild): any
	local len = f32(Vars.tilesize * (self.block.areaSize + self.block.size) / 2)
	local unitX = f32(self.x + Geometry.d4x(self.rotation) * len)
	local unitY = f32(self.y + Geometry.d4y(self.rotation) * len)
	return Tmp.v4:set(unitX, unitY)
end

function UnitAssemblerBuild.moduleFits(
	self: UnitAssemblerBuild,
	other: any,
	ox: number,
	oy: number,
	rotation: number
): boolean
	local forward = f32(f32(other.size / 2) + 0.5)
	local dx = f32(ox + f32(f32(Geometry.d4x(rotation) * forward) * Vars.tilesize))
	local dy = f32(oy + f32(f32(Geometry.d4y(rotation) * forward) * Vars.tilesize))

	local spawnAt = self:getUnitSpawn()

	if Tile.relativeTo(ox, oy, spawnAt.x, spawnAt.y) ~= rotation then
		return false
	end

	local dst = Num.max(math.abs(f32(dx - spawnAt.x)), math.abs(f32(dy - spawnAt.y)))
	return Mathf.equal(dst, f32(Vars.tilesize * self.block.areaSize / 2 - Vars.tilesize / 2))
end

function UnitAssemblerBuild.updateModules(self: UnitAssemblerBuild, build: any)
	self.modules:addUnique(build)
	self:checkTier()
end

function UnitAssemblerBuild.removeModule(self: UnitAssemblerBuild, build: any)
	self.modules:remove(build)
	self:checkTier()
end

function UnitAssemblerBuild.checkTier(self: UnitAssemblerBuild)
	local modules = self.modules
	modules:sortFloatf(function(b: any): number
		return b:tier()
	end)
	local max = 0
	for i = 0, modules.size - 1 do
		local tier = modules:get(i):tier()
		if tier == max or tier == max + 1 then
			max = tier
		else
			--tier gap, TODO warning?
			break
		end
	end

	self.currentTier = max
end

function UnitAssemblerBuild.unit(self: UnitAssemblerBuild): any
	return self:plan().unit
end

function UnitAssemblerBuild.plan(self: UnitAssemblerBuild): any
	--clamp plan pos
	local plans = self.block.plans
	return plans:get(math.min(self.currentTier, plans.size - 1))
end

function UnitAssemblerBuild.shouldConsume(self: UnitAssemblerBuild): boolean
	local block = self.block
	--liquid is only consumed when building is being done
	return self.enabled
		and not self.wasOccupied
		and Units.canCreate(self.team, self:plan().unit)
		and block.consPayload:efficiency(self) > 0
		and block.consItem:efficiency(self) > 0
		and self.team:activateUnitFactories()
end

function UnitAssemblerBuild.drawSelect(self: UnitAssemblerBuild)
	(PayloadBlockBuild :: any).drawSelect(self)
	for _, module in self.modules :: any do
		Drawf.selected(module, Pal.accent)
	end

	Drawf.dashRect(
		Tmp.c1:set(Pal.accent):lerp(Pal.remove, self.invalidWarmup),
		self.block:getRect(Tmp.r1, self.x, self.y, self.rotation)
	)
end

function UnitAssemblerBuild.display(self: UnitAssemblerBuild, into: any)
	(PayloadBlockBuild :: any).display(self, into)

	if self.team ~= (Vars.player :: any).team then
		return
	end

	into:row()
	into:tableCons(function(t: any)
		t:left():defaults():left()

		local prev: any = nil
		for i = 0, self.modules.size - 1 do
			local mod = self.modules:get(i)
			if prev == mod.block then
				continue
			end
			--TODO crosses for missing reqs?
			t:image(mod.block.uiIcon):size(Vars.iconMed):padRight(4)

			prev = mod.block
		end

		t:label(function(): string
			return "[accent] -> []" .. self:unit():emoji() .. " " .. self:unit().localizedName
		end)
	end)
		:pad(4)
		:padLeft(0)
		:fillX()
		:left()
end

function UnitAssemblerBuild.updateTile(self: UnitAssemblerBuild)
	local block = self.block
	local drones = self.units
	local rules = Vars.state.rules
	if not self.readUnits:isEmpty() then
		drones:clear()
		self.readUnits:each(function(i: number)
			local unit = Groups.unit:getByID(i)
			if unit ~= nil then
				drones:add(unit)
			end
		end)
		self.readUnits:clear()
	end

	if self.lastTier ~= self.currentTier then
		if self.lastTier >= 0 then
			self.progressField = 0
		end

		self.lastTier = if self.lastTier == -2 then -1 else self.currentTier
	end

	--read newly synced drones on client end
	if drones.size < block.dronesCreated and self.whenSyncedUnits.size > 0 then
		self.whenSyncedUnits:each(function(id: number)
			local unit = Groups.unit:getByID(id)
			if unit ~= nil then
				drones:addUnique(unit)
			end
		end)
	end

	drones:removeAll(function(u: any): boolean
		return not u:isAdded() or u.dead or not isAssemblerAI(u.controller)
	end)

	--unsupported
	if not self:allowUpdate() then
		self.progressField = 0
		drones:each(function(u: any)
			u:kill()
		end)
		drones:clear()
	end

	local powerStatus = if not self.enabled then 0 elseif self.power == nil then 1 else self.power.status
	self.powerWarmup = Mathf.lerpDelta(powerStatus, if powerStatus > f32(0.0001) then 1 else 0, f32(0.1))
	self.droneWarmup =
		Mathf.lerpDelta(self.droneWarmup, if drones.size < block.dronesCreated then powerStatus else 0, f32(0.1))
	self.totalDroneProgress = f32(self.totalDroneProgress + f32(self.droneWarmup * self:delta()))

	if drones.size < block.dronesCreated and self.enabled then
		self.droneProgress = f32(
			self.droneProgress
				+ f32(
					f32(f32(self:delta() * Rules.unitBuildSpeed(rules, self.team)) * powerStatus)
						/ block.droneConstructTime
				)
		)
		if self.droneProgress >= 1 and not Vars.net:client() then
			local unit = block.droneType:create(self.team)
			--If a unit isn't using AssemblerAI, it's bugged, likely because of an incorrect data patch or mod.
			--In that case, just ignore it and don't spawn anything
			if isAssemblerAI(unit.controller) then
				if EntityProcess.is(unit, "BuildingTetherComp") then
					unit.building = self
				end
				unit:set(self.x, self.y)
				unit.rotation = 90
				unit:add()
				drones:add(unit)
				Call.assemblerDroneSpawned(self.tile, unit.id)
			else
				self.droneProgress = 0
			end
		end
	end

	if drones.size >= block.dronesCreated then
		self.droneProgress = 0
	end

	local spawnAt = self:getUnitSpawn()

	if self:moveInPayload() and not self.wasOccupied then
		self:yeetPayload(self.payload)
		self.payload = nil
	end

	--arrange units around perimeter
	for i = 0, drones.size - 1 do
		local ai = drones:get(i).controller

		ai.targetPos
			:trns(f32(i * 90 + 45), f32(f32(f32(block.areaSize / 2) * Mathf.sqrt2) * Vars.tilesize))
			:add(spawnAt)
		ai.targetAngle = i * 90 + 45 + 180
	end

	self.wasOccupied = self:checkSolid(spawnAt, false)
	local visualOccupied = self:checkSolid(spawnAt, true)
	local eff = f32(drones:count(function(u: any): boolean
		return u.controller:inPosition()
	end) / block.dronesCreated)

	self.sameTypeWarmup =
		Mathf.lerpDelta(self.sameTypeWarmup, if self.wasOccupied and not visualOccupied then 0 else 1, f32(0.1))
	self.invalidWarmup = Mathf.lerpDelta(self.invalidWarmup, if visualOccupied then 1 else 0, f32(0.1))

	local plan = self:plan()

	--check if all requirements are met
	if not self.wasOccupied and self.efficiency > 0 and Units.canCreate(self.team, plan.unit) then
		self.warmupField = Mathf.lerpDelta(self.warmupField, self.efficiency, f32(0.1))

		self.progressField = f32(
			self.progressField + f32(f32(f32(self:edelta() * Rules.unitBuildSpeed(rules, self.team)) * eff) / plan.time)
		)
		if self.progressField >= 1 then
			Call.assemblerUnitSpawned(self.tile)
		end
	else
		self.warmupField = Mathf.lerpDelta(self.warmupField, 0, f32(0.1))
	end
end

function UnitAssemblerBuild.droneSpawned(self: UnitAssemblerBuild, id: number)
	Fx.spawn:at(self.x, self.y)
	self.droneProgress = 0
	if Vars.net:client() then
		self.whenSyncedUnits:add(id)
	end
end

function UnitAssemblerBuild.spawned(self: UnitAssemblerBuild)
	local plan = self:plan()
	local spawnAt = self:getUnitSpawn()
	self:consume()

	local unit = plan.unit:create(self.team)
	if unit:isCommandable() and self.commandPos ~= nil then
		unit:command():commandPosition(self.commandPos)
	end
	local ux = f32(spawnAt.x + Mathf.range(f32(0.001)))
	unit:set(ux, f32(spawnAt.y + Mathf.range(f32(0.001))))
	unit.rotation = self:rotdeg()
	local targetBuild = unit:buildOn()
	--'source' is the target build instead of this building; this is because some blocks only accept things from certain angles, and this is a non-standard payload
	local payload = UnitPayload.new(unit)
	if targetBuild ~= nil and targetBuild.team == self.team and targetBuild:acceptPayload(targetBuild, payload) then
		targetBuild:handlePayload(targetBuild, payload)
	elseif not Vars.net:client() then
		unit:add()
		Units.notifyUnitSpawn(unit)
	end

	self.block.createSound:at(spawnAt.x, spawnAt.y, f32(1 + Mathf.range(f32(0.06))), self.block.createSoundVolume)

	self.progressField = 0
	Fx.unitAssemble:at(spawnAt.x, spawnAt.y, f32(self:rotdeg() - 90), plan.unit)
	self.blocks:clear()

	Events.fire(EventType.UnitCreateEvent.new(unit, self))
end

function UnitAssemblerBuild.draw(self: UnitAssemblerBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)

	--draw input conveyors
	for i = 0, 3 do
		if self:blends(i) and i ~= self.rotation then
			Draw.rect(block.inRegion, self.x, self.y, i * 90 - 180)
		end
	end

	Draw.rect(if self.rotation >= 2 then block.sideRegion2 else block.sideRegion1, self.x, self.y, self:rotdeg())

	Draw.z(Layer.blockOver)

	self.payRotation = self:rotdeg()
	self:drawPayload()

	Draw.z(Layer.blockOver + 0.1)

	Draw.rect(block.topRegion, self.x, self.y)

	if self:isPayload() then
		return
	end

	--draw drone construction
	if self.droneWarmup > f32(0.001) then
		Draw.draw(Layer.blockOver + 0.2, function()
			Drawf.construct(
				self,
				block.droneType.fullIcon,
				Pal.accent,
				0,
				self.droneProgress,
				self.droneWarmup,
				self.totalDroneProgress,
				14
			)
		end)
	end

	local spawnAt = self:getUnitSpawn()
	local sx, sy = spawnAt.x, spawnAt.y

	local plan = self:plan()

	--draw the unit construction as outline
	Draw.draw(Layer.blockBuilding, function()
		Draw.color(Pal.accent, self.warmupField)

		local shader = Shaders.blockbuild
		shader.region = plan.unit.fullIcon
		shader.time = Time.time
		shader.alpha = self.warmupField
		--margin due to units not taking up whole region
		shader.progress = Mathf.clamp(f32(self.progressField + f32(0.05)))

		Draw.rect(plan.unit.fullIcon, sx, sy, self:rotdeg() - 90)
		Draw.flush()
		Draw.color()
		shader.alpha = 1
	end)

	Draw.reset()

	Draw.z(Layer.buildBeam)

	--draw unit silhouette
	Draw.mixcol(Tmp.c1:set(Pal.accent):lerp(Pal.remove, self.invalidWarmup), 1)
	Draw.alpha(math.min(self.powerWarmup, self.sameTypeWarmup))
	Draw.rect(plan.unit.fullIcon, sx, sy, self:rotdeg() - 90)

	--build beams do not draw when invalid
	Draw.alpha(math.min(f32(1 - self.invalidWarmup), self.warmupField))

	--draw build beams
	for _, unit in self.units do
		if not unit.controller:inPosition() then
			continue
		end

		local px = unit.x + Angles.trnsx(unit.rotation, unit.type.buildBeamOffset)
		local py = unit.y + Angles.trnsy(unit.rotation, unit.type.buildBeamOffset)

		Drawf.buildBeam(px, py, spawnAt.x, spawnAt.y, plan.unit.hitSize / 2)
	end

	--fill square in middle
	Fill.square(spawnAt.x, spawnAt.y, plan.unit.hitSize / 2)

	Draw.reset()

	Draw.z(Layer.buildBeam)

	local fulls = block.areaSize * Vars.tilesize / 2

	--draw full area
	Lines.stroke(2, Pal.accent)
	Draw.alpha(self.powerWarmup)
	Drawf.dashRectBasic(spawnAt.x - fulls, spawnAt.y - fulls, fulls * 2, fulls * 2)

	Draw.reset()

	local outSize = plan.unit.hitSize + 9

	if self.invalidWarmup > 0 then
		--draw small square for area
		Lines.stroke(2, Tmp.c3:set(Pal.accent):lerp(Pal.remove, self.invalidWarmup):aFloat(self.invalidWarmup))
		Drawf.dashSquareBasic(spawnAt.x, spawnAt.y, outSize)
	end

	Draw.reset()
end

function UnitAssemblerBuild.checkSolid(self: UnitAssemblerBuild, v: any, same: boolean): boolean
	local output = self:unit()
	local hsize = f32(output.hitSize * f32(1.4))
	local half = f32(hsize / 2)
	return (
		not output.flying
		and Vars.collisions:overlapsTile(
			Tmp.r1:setCentered(v.x, v.y, output.hitSize),
			(require :: any)("../../../entities/EntityCollisions").solid
		)
	)
		or Units.anyEntities(f32(v.x - half), f32(v.y - half), hsize, hsize, function(u: any): boolean
			return (not same or u.type ~= output)
				and not u.spawnedByCore
				and (
					(u.type.allowLegStep and output.allowLegStep)
					or (output.flying and u:isFlying())
					or (not output.flying and u:isGrounded())
				)
		end)
end

-- Whether this block is ready to produce units, e.g. requirements met.
function UnitAssemblerBuild.ready(self: UnitAssemblerBuild): boolean
	return self.efficiency > 0 and not self.wasOccupied
end

function UnitAssemblerBuild.yeetPayload(self: UnitAssemblerBuild, payload: any)
	local spawnAt = self:getUnitSpawn()
	self.blocks:add(payload:content(), 1)
	local rot = payload:angleTo(spawnAt)
	Fx.shootPayloadDriver:at(payload:x(), payload:y(), rot)
	Fx.payloadDeposit:at(payload:x(), payload:y(), rot, YeetData.new(spawnAt:cpy(), payload:content()))
	Sounds.shootPayload:at(self.x, self.y, f32(1 + Mathf.range(f32(0.1))), 1)
end

function UnitAssemblerBuild.status(self: UnitAssemblerBuild): any
	if not self.team:activateUnitFactories() then
		return BlockStatus.inactiveUnitFactory
	end
	return PayloadBlockBuild.status(self)
end

function UnitAssemblerBuild.sense(self: UnitAssemblerBuild, sensor: any): number
	if sensor == LAccess.progress then
		return self.progressField
	end
	return PayloadBlockBuild.sense(self, sensor)
end

function UnitAssemblerBuild.acceptUnitPayload(self: UnitAssemblerBuild, unit: any): boolean
	return self:plan().requirements:containsBoolf(function(b: any): boolean
		return b.item == unit.type
			and self.blocks:get(unit.type)
				< Mathf.round(f32(b.amount * Rules.unitCost(Vars.state.rules, self.team)))
	end)
end

function UnitAssemblerBuild.getPayloads(self: UnitAssemblerBuild): any
	return self.blocks
end

function UnitAssemblerBuild.acceptPayload(self: UnitAssemblerBuild, source: any, payload: any): boolean
	local fromModule = Building.instanceOf(source, UnitAssemblerModuleBuild)
	return (self.payload == nil or fromModule)
		and self:plan().requirements:containsBoolf(function(b: any): boolean
			return b.item == payload:content()
				and self.blocks:get(payload:content())
					< Mathf.round(f32(b.amount * Rules.unitCost(Vars.state.rules, self.team))) - (if fromModule
							and self.payload ~= nil
							and self.payload:contentEquals(payload)
						then 1
						else 0)
		end)
end

function UnitAssemblerBuild.getMaximumAccepted(self: UnitAssemblerBuild, item: any): number
	return Mathf.round(f32(self.block.capacities[item.id + 1] * Rules.unitCost(Vars.state.rules, self.team)))
end

function UnitAssemblerBuild.acceptItem(self: UnitAssemblerBuild, _source: any, item: any): boolean
	local itemReq = self:plan().itemReq
	return itemReq ~= nil
		and self.items:get(item) < self:getMaximumAccepted(item)
		and Structs.containsBoolf(itemReq, function(stack: any): boolean
			return stack.item == item
		end)
end

function UnitAssemblerBuild.getCommandPosition(self: UnitAssemblerBuild): any?
	return self.commandPos
end

function UnitAssemblerBuild.onCommand(self: UnitAssemblerBuild, target: any)
	self.commandPos = target
end

function UnitAssemblerBuild.version(_self: UnitAssemblerBuild): number
	return 1
end

function UnitAssemblerBuild.write(self: UnitAssemblerBuild, write: any)
	PayloadBlockBuild.write(self, write)

	write:f(self.progressField)
	write:b(self.units.size)
	for _, unit in self.units do
		write:i(unit.id)
	end

	self.blocks:write(write)
	TypeIO.writeVecNullable(write, self.commandPos)
end

function UnitAssemblerBuild.read(self: UnitAssemblerBuild, read: any, revision: number)
	PayloadBlockBuild.read(self, read, revision)
	self.progressField = read:f()
	local count = read:b()
	self.readUnits:clear()
	for _ = 1, count do
		self.readUnits:add(read:i())
	end
	self.whenSyncedUnits:clear()

	self.blocks:read(read)
	if revision >= 1 then
		self.commandPos = TypeIO.readVecNullable(read)
	end
end

-- Upstream's server remotes (Call.assemblerUnitSpawned, Call.assemblerDroneSpawned).
function UnitAssembler.assemblerUnitSpawned(tile: any)
	if tile == nil or not Building.instanceOf(tile.build, UnitAssemblerBuild) then
		return
	end
	tile.build:spawned()
end

function UnitAssembler.assemblerDroneSpawned(tile: any, id: number)
	if tile == nil or not Building.instanceOf(tile.build, UnitAssemblerBuild) then
		return
	end
	tile.build:droneSpawned(id)
end

-- Whether x is a UnitAssembler: its class, or a superclass of its class, is UnitAssembler.
function UnitAssembler.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitAssembler then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitAssembler
