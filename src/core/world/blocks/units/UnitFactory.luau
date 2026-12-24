--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitFactory.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field progress is progressField.

-- Builds the unit of the configured plan from the plan's items and slides
-- it out as a payload. Neither the player nor the content sets its item
-- capacity: init derives a per-item capacity from the plans, twice the
-- largest stack, and every consumer's amounts scale by the team's unit
-- cost.
--
-- The translation: Integer.class, one config key, is Block.INTEGER
-- (Block's header), UnitType.class and UnitCommand.class their modules,
-- and the handlers write the building's currentPlan, progress and command
-- as upstream's do, the Integer one's through the building's unit(). A
-- plan (UnitPlan, upstream's nested class, here UnitFactory.UnitPlan) is
-- its unit, its time and its item requirements; a content build's plans
-- are the dump's plain values of that shape. The dynamic consumer is live
-- over a fake building's currentPlan, clamped to the last plan.
local Bar = require("../../../ui/Bar")
local Block = require("../../Block")
local BlockStatus = require("../../meta/BlockStatus")
local ButtonGroup = require("../../../arc/scene/ui/ButtonGroup")
local Color = require("../../../arc/graphics/Color")
local ConsumeItemDynamic = require("../../consumers/ConsumeItemDynamic")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fonts = require("../../../ui/Fonts")
local Icon = require("../../../gen/Icon")
local Iconc = require("../../../gen/Iconc")
local Idle = require("../../../entities/Idle")
local ItemSelection = require("../ItemSelection")
local ItemStack = require("../../../type/ItemStack")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Rules = require("../../../game/Rules")
local Scaling = require("../../../arc/util/Scaling")
local Seq = require("../../../arc/struct/Seq")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatValues = require("../../meta/StatValues")
local Strings = require("../../../arc/util/Strings")
local Structs = require("../../../arc/util/Structs")
local Styles = require("../../../ui/Styles")
local Table = require("../../../arc/scene/ui/layout/Table")
local Tex = require("../../../gen/Tex")
local TextureRegionDrawable = require("../../../arc/scene/style/TextureRegionDrawable")
local TypeIO = require("../../../io/TypeIO")
local UnitBlock = require("./UnitBlock")
local UnitCommand = require("../../../ai/UnitCommand")
local UnitPayload = require("../payloads/UnitPayload")
local UnitType = require("../../../type/UnitType")
local Units = require("../../../entities/Units")
local Vars = require("../../../Vars")

local f32 = Num.f32

local UnitFactory = setmetatable({}, UnitBlock)
UnitFactory.__index = UnitFactory

export type UnitFactory = any

local UnitPlan = {}
UnitPlan.__index = UnitPlan
UnitFactory.UnitPlan = UnitPlan

export type UnitPlan = any

function UnitPlan.new(unit: any?, planTime: number?, requirements: { any }?): UnitPlan
	local self = setmetatable({}, UnitPlan)
	self.unit = unit
	self.time = planTime or 0
	self.requirements = requirements
	return self
end

-- What a building's plan takes: Java's lambda in the constructor.
local function requirements(self: UnitFactory): (any) -> { any }
	return function(e: any): { any }
		return if e.currentPlan ~= -1
			then self.plans:get(math.min(e.currentPlan, self.plans.size - 1)).requirements
			else ItemStack.empty
	end
end

function UnitFactory.construct(self: UnitFactory, name: string)
	UnitBlock.construct(self, name)
	self.capacities = {}
	self.plans = Seq.new(4)
	self.createSound = Sounds.unitCreate
	self.createSoundVolume = 1

	self.update = true
	self.hasPower = true
	self.hasItems = true
	self.solid = true
	self.configurable = true
	self.clearOnDoubleTap = true
	self.outputsPayload = true
	self.rotate = true
	self.regionRotated1 = 1
	self.commandable = true
	self.ambientSound = Sounds.loopUnitBuilding
	self.ambientSoundVolume = f32(0.09)

	self:config(Block.INTEGER, function(build: any, i: number)
		if not self.configurable then
			return
		end

		if build.currentPlan == i then
			return
		end
		build.currentPlan = if i < 0 or i >= self.plans.size then -1 else i
		build.progressField = 0
		if build.command ~= nil and (build:unit() == nil or not build:unit().commands:contains(build.command)) then
			build.command = nil
		end
	end)

	self:config(UnitType, function(build: any, val: any)
		if not self.configurable then
			return
		end

		local nxt = self.plans:indexOfBoolf(function(p: any): boolean
			return p.unit == val
		end)
		if build.currentPlan == nxt then
			return
		end
		build.currentPlan = nxt
		build.progressField = 0
		if build.command ~= nil and not val.commands:contains(build.command) then
			build.command = nil
		end
	end)

	self:config(UnitCommand, function(build: any, command: any)
		build.command = command
	end)
	self:configClear(function(build: any)
		build.command = nil
	end)

	self:consume(ConsumeItemDynamic.new(requirements(self)))
end

function UnitFactory.new(name: string): UnitFactory
	local self = setmetatable({}, UnitFactory)
	UnitFactory.construct(self, name)
	return self
end

function UnitFactory.init(self: UnitFactory)
	self:initCapacities()
	-- The content dump holds a marker for the constructor's lambda, so a loaded block's consumer gets it back.
	self.consumeBuilder:each(function(c: any)
		if type(c.items) == "table" and c.items["$lambda"] == "mindustry.world.blocks.units.UnitFactory" then
			c.items = requirements(self)
		end
	end)
	UnitBlock.init(self)
end

function UnitFactory.afterPatch(self: UnitFactory)
	self:initCapacities()
	UnitBlock.afterPatch(self)
end

function UnitFactory.initCapacities(self: UnitFactory)
	self.capacities = table.create(Vars.content:items().size, 0)
	--unit factories can't control their own capacity externally, setting the value does nothing
	self.itemCapacity = 10
	for _, plan in self.plans do
		for _, stack in plan.requirements do
			self.capacities[stack.item.id + 1] = math.max(self.capacities[stack.item.id + 1], stack.amount * 2)
			self.itemCapacity = math.max(self.itemCapacity, stack.amount * 2)
		end
	end

	self.consumeBuilder:each(function(c: any)
		c.multiplier = function(b: any): number
			return Rules.unitCost(Vars.state.rules, b.team)
		end
	end)
end

function UnitFactory.checkContentArrayCapacity(self: UnitFactory, items: number, liquids: number)
	UnitBlock.checkContentArrayCapacity(self, items, liquids)
	if #self.capacities ~= items then
		local copied = table.create(items, 0)
		table.move(self.capacities, 1, math.min(#self.capacities, items), 1, copied)
		self.capacities = copied
	end
end

function UnitFactory.setBars(self: UnitFactory)
	UnitBlock.setBars(self)
	self:addBar("progress", function(e: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.progress", { Strings.autoFixed(f32(e:fraction() * 100), 0) })
		end, function(): any
			return Pal.ammo
		end, function(): number
			return e:fraction()
		end)
	end)

	self:addBar("units", function(e: any): any
		return Bar.new(function(): string
			return if e:unit() == nil
				then "[lightgray]" .. utf8.char(Iconc.cancel)
				else Core.bundle:format("bar.unitcap", {
					Fonts.getUnicodeStr(e:unit().name),
					e.team:data():countType(e:unit()),
					if e:unit().useUnitCap then Units.getStringCap(e.team) else "∞",
				})
		end, function(): any
			return Pal.power
		end, function(): number
			return if e:unit() == nil
				then 0
				else if e:unit().useUnitCap
					then f32(e.team:data():countType(e:unit()) / Units.getCap(e.team))
					else 1
		end)
	end)
end

function UnitFactory.outputsItems(_self: UnitFactory): boolean
	return false
end

function UnitFactory.setStats(self: UnitFactory)
	UnitBlock.setStats(self)

	self.stats:remove(Stat.itemCapacity)

	self.stats:add(Stat.output, function(table_: any)
		table_:row()

		for _, plan in self.plans do
			table_
				:table(Styles.grayPanel, function(t: any)
					if plan.unit:isBanned() then
						t:image(Icon.cancel):color(Pal.remove):size(40)
						return
					end

					if plan.unit:unlockedNow() then
						t:image(plan.unit.uiIcon):size(40):pad(10):left():scaling(Scaling.fit):with(function(i: any)
							StatValues.withTooltip(i, plan.unit)
						end)
						t
							:tableCons(function(info: any)
								info:add(plan.unit.localizedName):left()
								info:row()
								info
									:add(
										Strings.autoFixed(f32(plan.time / 60), 1)
											.. " "
											.. Core.bundle:get("unit.seconds")
									)
									:color(Color.lightGray)
							end)
							:left()

						t:tableCons(function(req: any)
							req:right()
							for i, stack in plan.requirements do
								if (i - 1) % 6 == 0 then
									req:row()
								end

								req:add(StatValues.displayItemInt(stack.item, stack.amount, plan.time, true)):pad(5)
							end
						end)
							:right()
							:grow()
							:pad(10)
					else
						t:image(Icon.lock):color(Pal.darkerGray):size(40)
					end
				end)
				:growX()
				:pad(5)
			table_:row()
		end
	end)
end

function UnitFactory.icons(self: UnitFactory): { any }
	return { self.region, self.outRegion, self.topRegion }
end

function UnitFactory.drawPlanRegion(self: UnitFactory, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.outRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
end

function UnitFactory.getPlanConfigs(self: UnitFactory, options: any)
	for _, plan in self.plans do
		if not plan.unit:isBanned() then
			options:add(plan.unit)
		end
	end
end

-- UnitFactoryBuild: builds the unit of currentPlan, an index into the block's plans or -1.
local UnitBuild = UnitBlock.UnitBuild
local UnitFactoryBuild = setmetatable({}, UnitBuild)
UnitFactoryBuild.__index = UnitFactoryBuild
UnitFactory.UnitFactoryBuild = UnitFactoryBuild
UnitFactory.buildClass = UnitFactoryBuild

export type UnitFactoryBuild = any

function UnitFactoryBuild.construct(self: UnitFactoryBuild, block: any)
	UnitBuild.construct(self, block)
	self.commandPos = nil
	self.command = nil
	self.currentPlan = -1
end

function UnitFactoryBuild.fraction(self: UnitFactoryBuild): number
	return if self.currentPlan == -1 then 0 else f32(self.progressField / self.block.plans:get(self.currentPlan).time)
end

function UnitFactoryBuild.canSetCommand(self: UnitFactoryBuild): boolean
	local output = self:unit()
	return output ~= nil and output.commands.size > 1 and output.allowChangeCommands
end

function UnitFactoryBuild.created(self: UnitFactoryBuild)
	--auto-set to the first plan, it's better than nothing.
	if self.currentPlan == -1 then
		self.currentPlan = self.block.plans:indexOfBoolf(function(u: any): boolean
			return u.unit:unlockedNow()
		end)
	end
end

function UnitFactoryBuild.drawSelect(self: UnitFactoryBuild)
	(UnitBuild :: any).drawSelect(self)
	local plans = self.block.plans
	if plans.size > 1 and self.currentPlan ~= -1 and self.currentPlan < plans.size then
		self:drawItemSelection(plans:get(self.currentPlan).unit)
	end
end

function UnitFactoryBuild.getCommandPosition(self: UnitFactoryBuild): any?
	return self.commandPos
end

function UnitFactoryBuild.onCommand(self: UnitFactoryBuild, target: any)
	self.commandPos = target
	if self.command ~= nil and self.command.snapToBuilding then
		local build = Vars.world:buildWorld(target.x, target.y)
		if build ~= nil and build.team == self.team then
			self.commandPos:set(build)
		end
	end
end

function UnitFactoryBuild.senseObject(self: UnitFactoryBuild, sensor: any): any
	if sensor == LAccess.config then
		return if self.currentPlan == -1 then nil else self.block.plans:get(self.currentPlan).unit
	end
	return UnitBuild.senseObject(self, sensor)
end

function UnitFactoryBuild.sense(self: UnitFactoryBuild, sensor: any): number
	if sensor == LAccess.progress then
		return Mathf.clamp(self:fraction())
	end
	if sensor == LAccess.itemCapacity then
		return Mathf.round(f32(self.block.itemCapacity * Rules.unitCost(Vars.state.rules, self.team)))
	end
	return UnitBuild.sense(self, sensor)
end

function UnitFactoryBuild.buildConfiguration(self: UnitFactoryBuild, into: any)
	local block = self.block
	local units = block.plans
		:map(function(u: any): any
			return u.unit
		end)
		:retainAll(function(u: any): boolean
			return u:unlockedNow() and not u:isBanned()
		end)

	if units:any() then
		ItemSelection.buildTable(block, into, units, function(): any
			return if self.currentPlan == -1 then nil else block.plans:get(self.currentPlan).unit
		end, function(unit: any)
			self:configure(block.plans:indexOfBoolf(function(u: any): boolean
				return u.unit == unit
			end))
		end, block.selectionRows, block.selectionColumns)

		into:row()

		local commands: any = Table.new()
		commands:top():left()

		local function rebuildCommands()
			commands:clear()
			commands:background(nil)
			local unit = self:unit()
			if unit ~= nil and self:canSetCommand() then
				commands:background(Styles.black6)
				local group = ButtonGroup.new()
				group:setMinCheckCount(0)
				local i, columns = 0, Mathf.clamp(units.size, 2, block.selectionColumns)
				local list = unit.commands

				commands:image(Tex.whiteui, Pal.gray):height(4):growX():colspan(columns):row()

				for _, item in list do
					local button = commands
						:button(item:getIcon(), Styles.clearNoneTogglei, 40, function()
							self:configure(item)
						end)
						:tooltip(item:localized())
						:group(group)
						:get()

					button:update(function()
						button:setChecked(self.command == item or (self.command == nil and unit.defaultCommand == item))
					end)

					i += 1
					if i % columns == 0 then
						commands:row()
					end
				end

				if list.size < columns then
					for _ = 0, columns - list.size - 1 do
						commands:add():size(40)
					end
				end
			end
		end

		rebuildCommands()

		-- Since the menu gets hidden when a new unit is selected, rebuilding it when the unit changes is unnecessary.

		into:row()

		into:add(commands):fillX():left()
	else
		into:table(Styles.black3, function(t: any)
			t:add("@none"):color(Color.lightGray)
		end)
	end
end

function UnitFactoryBuild.acceptPayload(_self: UnitFactoryBuild, _source: any, _payload: any): boolean
	return false
end

function UnitFactoryBuild.display(self: UnitFactoryBuild, into: any)
	(UnitBuild :: any).display(self, into)

	local plans = self.block.plans
	local reg = TextureRegionDrawable.new()

	into:row()
	into:tableCons(function(t: any)
		t:left()
		t:image()
			:update(function(i: any)
				i:setDrawable(
					if self.currentPlan == -1 then Icon.cancel else reg:set(plans:get(self.currentPlan).unit.uiIcon)
				)
				i:setScaling(Scaling.fit)
				i:setColor(if self.currentPlan == -1 then Color.lightGray else Color.white)
			end)
			:size(32)
			:padBottom(-4)
			:padRight(2)
		t:label(function(): string
			return if self.currentPlan == -1 then "@none" else plans:get(self.currentPlan).unit.localizedName
		end)
			:wrap()
			:width(230)
			:color(Color.lightGray)
	end):left()
end

function UnitFactoryBuild.config(self: UnitFactoryBuild): any?
	return self.currentPlan
end

function UnitFactoryBuild.draw(self: UnitFactoryBuild)
	Idle.settled(self)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)
	Draw.rect(block.outRegion, self.x, self.y, self:rotdeg())

	if self.currentPlan ~= -1 then
		local plan = block.plans:get(self.currentPlan)
		Draw.draw(Layer.blockOver, function()
			Drawf.construct(
				self,
				plan.unit,
				self:rotdeg() - 90,
				f32(self.progressField / plan.time),
				self.speedScl,
				self.time
			)
		end)
	end

	Draw.z(Layer.blockOver)

	self.payRotation = self:rotdeg()
	self:drawPayload()

	Draw.z(Layer.blockOver + 0.1)

	Draw.rect(block.topRegion, self.x, self.y)
end

function UnitFactoryBuild.updateTile(self: UnitFactoryBuild)
	local block = self.block
	local plans = block.plans
	if not block.configurable then
		self.currentPlan = 0
	end

	if self.currentPlan < 0 or self.currentPlan >= plans.size then
		self.currentPlan = -1
	end

	if self.efficiency > 0 and self.currentPlan ~= -1 then
		local buildSpeed = Rules.unitBuildSpeed(Vars.state.rules, self.team)
		self.time = f32(self.time + f32(f32(self:edelta() * self.speedScl) * buildSpeed))
		self.progressField = f32(self.progressField + f32(self:edelta() * buildSpeed))
		self.speedScl = Mathf.lerpDelta(self.speedScl, 1, f32(0.05))
	else
		self.speedScl = Mathf.lerpDelta(self.speedScl, 0, f32(0.05))
	end

	self:moveOutPayload()

	if self.currentPlan ~= -1 and self.payload == nil then
		local plan = plans:get(self.currentPlan)

		--make sure to reset plan when the unit got banned after placement
		if plan.unit:isBanned() then
			self.currentPlan = -1
			return
		end

		if self.progressField >= plan.time then
			self.progressField = math.fmod(self.progressField, 1)

			local unit = plan.unit:create(self.team)
			if unit:isCommandable() then
				if self.commandPos ~= nil then
					unit:command():commandPosition(self.commandPos)
				end

				unit:command():command(
					if self.command == nil and unit.type.defaultCommand ~= nil
						then unit.type.defaultCommand
						else self.command
				)
			end

			block.createSound:at(self, f32(1 + Mathf.range(f32(0.06))), block.createSoundVolume)
			self.payload = UnitPayload.new(unit)
			self.payVector:setZero()
			self:consume()
			Events.fire(EventType.UnitCreateEvent.new(self.payload.unit, self))
		end

		self.progressField = Mathf.clamp(self.progressField, 0, plan.time)
	else
		self.progressField = 0
	end
end

-- It rests while it builds nothing (Idle.luau). When factories begin to work goes by the world's time, so it rests no longer than until then.
function UnitFactoryBuild.idleFor(self: UnitFactoryBuild, updated: boolean?): number
	local plans, plan = self.block.plans, self.currentPlan
	if
		getmetatable(self :: any).updateTile ~= UnitFactoryBuild.updateTile
		or not self.enabled
		or self.payload ~= nil
		or self.efficiency > 0
	then
		return 0
	elseif plan ~= -1 and (plans:get(plan).unit:isBanned() or self.progressField >= plans:get(plan).time) then
		return 0
	elseif not updated and self:shouldConsume() then
		-- Its efficiency is from its last update, when its time may not have come yet. Then it was 0 whatever the factory holds.
		return 0
	end
	local most = Idle.steady(self)
	if not self.team:activateUnitFactories() then
		-- It has to be up in the update before, however long the next one is: power graphs have their turn before buildings,
		-- and one that rests asks them for nothing.
		local begins = Rules.unitActivationDelay(Vars.state.rules, self.team)
		most = math.min(most, begins - Vars.state.tick - Vars.maxDeltaServer)
	end
	return most
end

function UnitFactoryBuild.catchUp(self: UnitFactoryBuild, idle: any, from: number, to: number)
	self.speedScl = Idle.lerps(idle, self.speedScl, 0, f32(0.05), from, to)
end

function UnitFactoryBuild.shouldConsume(self: UnitFactoryBuild): boolean
	if self.currentPlan == -1 then
		return false
	end
	return self.enabled and self.payload == nil and self.team:activateUnitFactories()
end

function UnitFactoryBuild.status(self: UnitFactoryBuild): any
	if not self.team:activateUnitFactories() then
		return BlockStatus.inactiveUnitFactory
	end
	return UnitBuild.status(self)
end

function UnitFactoryBuild.getMaximumAccepted(self: UnitFactoryBuild, item: any): number
	return Mathf.round(f32(self.block.capacities[item.id + 1] * Rules.unitCost(Vars.state.rules, self.team)))
end

function UnitFactoryBuild.acceptItem(self: UnitFactoryBuild, _source: any, item: any): boolean
	return self.currentPlan ~= -1
		and self.items:get(item) < self:getMaximumAccepted(item)
		and Structs.containsBoolf(self.block.plans:get(self.currentPlan).requirements, function(stack: any): boolean
			return stack.item == item
		end)
end
-- What acceptItem takes for any of its plans.
function UnitFactoryBuild.itemsTaken(self: UnitFactoryBuild): { boolean }
	local taken = table.create(Vars.content:items().size, false)
	for _, plan in self.block.plans do
		for _, stack in plan.requirements do
			taken[stack.item.id + 1] = true
		end
	end
	return taken
end

-- Its plan is part of its config.
Idle.accepting(UnitFactoryBuild, Idle.byItems)

function UnitFactoryBuild.unit(self: UnitFactoryBuild): any?
	return if self.currentPlan == -1 then nil else self.block.plans:get(self.currentPlan).unit
end

function UnitFactoryBuild.version(_self: UnitFactoryBuild): number
	return 3
end

function UnitFactoryBuild.write(self: UnitFactoryBuild, write: any)
	UnitBuild.write(self, write)
	write:f(self.progressField)
	write:s(self.currentPlan)
	TypeIO.writeVecNullable(write, self.commandPos)
	TypeIO.writeCommand(write, self.command)
end

function UnitFactoryBuild.read(self: UnitFactoryBuild, read: any, revision: number)
	UnitBuild.read(self, read, revision)
	self.progressField = read:f()
	self.currentPlan = read:s()
	if revision >= 2 then
		self.commandPos = TypeIO.readVecNullable(read)
	end

	if revision >= 3 then
		self.command = TypeIO.readCommand(read)
	end
end

-- Whether x is a UnitFactory: its class, or a superclass of its class, is UnitFactory.
function UnitFactory.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitFactory then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitFactory
