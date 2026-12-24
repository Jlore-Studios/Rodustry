--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/Reconstructor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the fields progress and constructing take a Field suffix.

-- Takes a unit in as a payload and rebuilds it as its upgrade, each pair
-- held in upgrades as {from, to}. Its item capacity comes from its
-- ConsumeItems, twice the largest stack, and every consumer's amounts
-- scale by the team's unit cost, as a factory's do.
--
-- The translation: UnitCommand.class, the config key, is the UnitCommand
-- module, and the handlers write the building's command as upstream's do.
-- initCapacities reads its ConsumeItems before Block's init runs, so it
-- first puts each dumped consumer back in its class
-- (Block.convertConsumers), as PayloadLoader's init does; upstream's are
-- born instances.
local Bar = require("../../../ui/Bar")
local BlockStatus = require("../../meta/BlockStatus")
local ButtonGroup = require("../../../arc/scene/ui/ButtonGroup")
local ConsumeItems = require("../../consumers/ConsumeItems")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Effect = require("../../../entities/Effect")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fonts = require("../../../ui/Fonts")
local Fx = require("../../../content/Fx")
local Graphics = require("../../../arc/Graphics")
local Icon = require("../../../gen/Icon")
local Iconc = require("../../../gen/Iconc")
local Idle = require("../../../entities/Idle")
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
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Strings = require("../../../arc/util/Strings")
local Styles = require("../../../ui/Styles")
local TypeIO = require("../../../io/TypeIO")
local UnitBlock = require("./UnitBlock")
local UnitCommand = require("../../../ai/UnitCommand")
local UnitPayload = require("../payloads/UnitPayload")
local Units = require("../../../entities/Units")
local Vars = require("../../../Vars")

local f32 = Num.f32
local SystemCursor = Graphics.Cursor.SystemCursor

local Reconstructor = setmetatable({}, UnitBlock)
Reconstructor.__index = Reconstructor

export type Reconstructor = any

function Reconstructor.construct(self: Reconstructor, name: string)
	UnitBlock.construct(self, name)
	self.constructTime = f32(60 * 2)
	self.upgrades = Seq.new()
	self.capacities = {}

	self.createSound = Sounds.unitCreate
	self.createSoundVolume = 1
	self.showAllCommands = true

	self.regionRotated1 = 1
	self.regionRotated2 = 2
	self.commandable = true
	self.ambientSound = Sounds.loopUnitBuilding
	self.configurable = true
	self:config(UnitCommand, function(build: any, command: any)
		build.command = command
	end)
	self:configClear(function(build: any)
		build.command = nil
	end)
end

function Reconstructor.new(name: string): Reconstructor
	local self = setmetatable({}, Reconstructor)
	Reconstructor.construct(self, name)
	return self
end

function Reconstructor.drawPlanRegion(self: Reconstructor, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.inRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.outRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy())
end

function Reconstructor.icons(self: Reconstructor): { any }
	return { self.region, self.inRegion, self.outRegion, self.topRegion }
end

function Reconstructor.setBars(self: Reconstructor)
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

function Reconstructor.setStats(self: Reconstructor)
	self.stats.timePeriod = self.constructTime
	UnitBlock.setStats(self)

	self.stats:add(Stat.productionTime, f32(self.constructTime / 60), StatUnit.seconds)
	self.stats:add(Stat.output, function(table_: any)
		table_:row()
		for _, upgrade in self.upgrades do
			local from, to = upgrade[1], upgrade[2]
			if from:unlockedNow() and to:unlockedNow() then
				table_
					:table(Styles.grayPanel, function(t: any)
						t:left()

						t:image(from.uiIcon):size(40):pad(10):left():scaling(Scaling.fit):with(function(i: any)
							StatValues.withTooltip(i, from)
						end)
						t:tableCons(function(info: any)
							info:add(from.localizedName):left()
							info:row()
						end)
							:pad(10)
							:left()
					end)
					:fill()
					:padTop(5)
					:padBottom(5)

				table_
					:table(Styles.grayPanel, function(t: any)
						t:image(Icon.right):color(Pal.darkishGray):size(40):pad(10)
					end)
					:fill()
					:padTop(5)
					:padBottom(5)

				table_
					:table(Styles.grayPanel, function(t: any)
						t:left()

						t:image(to.uiIcon):size(40):pad(10):right():scaling(Scaling.fit):with(function(i: any)
							StatValues.withTooltip(i, to)
						end)
						t:tableCons(function(info: any)
							info:add(to.localizedName):right()
							info:row()
						end)
							:pad(10)
							:right()
					end)
					:fill()
					:padTop(5)
					:padBottom(5)

				table_:row()
			end
		end
	end)
end

function Reconstructor.init(self: Reconstructor)
	self:initCapacities()
	UnitBlock.init(self)
end

function Reconstructor.afterPatch(self: Reconstructor)
	self:initCapacities()
	UnitBlock.afterPatch(self)
end

function Reconstructor.initCapacities(self: Reconstructor)
	self:convertConsumers()
	self.capacities = table.create(Vars.content:items().size, 0)
	self.itemCapacity = 10
	local cons = self:findConsumer(function(c: any): boolean
		return ConsumeItems.instanceOf(c)
	end)
	if cons ~= nil then
		for _, stack in cons.items do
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

function Reconstructor.checkContentArrayCapacity(self: Reconstructor, items: number, liquids: number)
	UnitBlock.checkContentArrayCapacity(self, items, liquids)
	if #self.capacities ~= items then
		local copied = table.create(items, 0)
		table.move(self.capacities, 1, math.min(#self.capacities, items), 1, copied)
		self.capacities = copied
	end
end

function Reconstructor.addUpgrade(self: Reconstructor, from: any, to: any)
	self.upgrades:add({ from, to })
end

-- ReconstructorBuild. constructing is constructing()'s value cached for the tick, so the field is constructingField.
local UnitBuild = UnitBlock.UnitBuild
local ReconstructorBuild = setmetatable({}, UnitBuild)
ReconstructorBuild.__index = ReconstructorBuild
Reconstructor.ReconstructorBuild = ReconstructorBuild
Reconstructor.buildClass = ReconstructorBuild

export type ReconstructorBuild = any

function ReconstructorBuild.construct(self: ReconstructorBuild, block: any)
	UnitBuild.construct(self, block)
	self.commandPos = nil
	self.command = nil
	self.constructingField = false
end

function ReconstructorBuild.fraction(self: ReconstructorBuild): number
	return f32(self.progressField / self.block.constructTime)
end

function ReconstructorBuild.getCommandPosition(self: ReconstructorBuild): any?
	return self.commandPos
end

function ReconstructorBuild.onCommand(self: ReconstructorBuild, target: any)
	self.commandPos = target
	if self.command ~= nil and self.command.snapToBuilding then
		local build = Vars.world:buildWorld(target.x, target.y)
		if build ~= nil and build.team == self.team then
			self.commandPos:set(build)
		end
	end
end

function ReconstructorBuild.acceptUnitPayload(self: ReconstructorBuild, unit: any): boolean
	return self:hasUpgrade(unit.type) and not self:upgrade(unit.type):isBanned()
end

function ReconstructorBuild.canSetCommand(self: ReconstructorBuild): boolean
	local output = self:unit()
	if self.block.showAllCommands then
		return output == nil or output.allowChangeCommands
	end
	return output ~= nil and output.commands.size > 1
end

function ReconstructorBuild.getCursor(self: ReconstructorBuild): any
	return if self:canSetCommand() then (UnitBuild :: any).getCursor(self) else SystemCursor.arrow
end

function ReconstructorBuild.shouldShowConfigure(self: ReconstructorBuild, _player: any): boolean
	return self:canSetCommand()
end

function ReconstructorBuild.buildConfiguration(self: ReconstructorBuild, into: any)
	local unit = self:unit()

	if not self.block.showAllCommands and unit == nil then
		return
	end

	local group = ButtonGroup.new()
	group:setMinCheckCount(0)
	local i, columns = 0, 5

	into:background(Styles.black6)

	local list = if unit == nil then Vars.content:unitCommands():copy() else (self:unit() :: any).commands
	for _, item in list do
		local button = into:button(item:getIcon(), Styles.clearNoneTogglei, 44, function()
			self:configure(item)
			self:deselect()
		end)
			:tooltip(item:localized())
			:group(group)
			:get()

		button:update(function()
			button:setChecked(
				self.command == item or (self.command == nil and unit ~= nil and unit.defaultCommand == item)
			)
		end)

		i += 1
		if i % columns == 0 then
			into:row()
		end
	end
end

function ReconstructorBuild.acceptPayload(self: ReconstructorBuild, source: any, payload: any): boolean
	if
		not (
			self.payload == nil
			and (self.enabled or source == self)
			and self:relativeTo(source) ~= self.rotation
			and UnitPayload.instanceOf(payload)
		)
	then
		return false
	end

	local upgrade = self:upgrade(payload.unit.type)

	if upgrade ~= nil then
		if not upgrade:unlockedNowHost() and not self.team:isAI() then
			--flash "not researched"
			payload:showOverlay(Icon.tree)
			Events.fire(EventType.Trigger.cannotUpgrade)
		end

		if upgrade:isBanned() then
			--flash an X, meaning 'banned'
			payload:showOverlay(Icon.cancel)
		end
	end

	return upgrade ~= nil and (self.team:isAI() or upgrade:unlockedNowHost()) and not upgrade:isBanned()
end

function ReconstructorBuild.status(self: ReconstructorBuild): any
	if not self.team:activateUnitFactories() then
		return BlockStatus.inactiveUnitFactory
	end
	return UnitBuild.status(self)
end

function ReconstructorBuild.getMaximumAccepted(self: ReconstructorBuild, item: any): number
	return Mathf.round(f32(self.block.capacities[item.id + 1] * Rules.unitCost(Vars.state.rules, self.team)))
end
Idle.accepting(ReconstructorBuild, Idle.byItems)

function ReconstructorBuild.overwrote(self: ReconstructorBuild, builds: any)
	if builds:first().block == self.block then
		self.items:add(builds:first().items)
	end
end

function ReconstructorBuild.draw(self: ReconstructorBuild)
	Idle.settled(self)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)

	--draw input
	local fallback = true
	for i = 0, 3 do
		if self:blends(i) and i ~= self.rotation then
			Draw.rect(block.inRegion, self.x, self.y, i * 90 - 180)
			fallback = false
		end
	end
	if fallback then
		Draw.rect(block.inRegion, self.x, self.y, self.rotation * 90)
	end

	Draw.rect(block.outRegion, self.x, self.y, self:rotdeg())

	if self:constructing() and self:hasArrived() then
		Draw.draw(Layer.blockOver, function()
			local payload = self.payload
			local done = f32(self.progressField / block.constructTime)
			Draw.alpha(f32(1 - done))
			Draw.rect(payload.unit.type.fullIcon, self.x, self.y, payload:rotation() - 90)
			Draw.reset()
			Drawf.construct(
				self,
				self:upgrade(payload.unit.type),
				payload:rotation() - 90,
				done,
				self.speedScl,
				self.time
			)
		end)
	else
		Draw.z(Layer.blockOver)

		self:drawPayload()
	end

	Draw.z(Layer.blockOver + 0.1)
	Draw.rect(block.topRegion, self.x, self.y)
end

function ReconstructorBuild.senseObject(self: ReconstructorBuild, sensor: any): any
	if sensor == LAccess.config then
		return self:unit()
	end
	return UnitBuild.senseObject(self, sensor)
end

function ReconstructorBuild.updateTile(self: ReconstructorBuild)
	--cache value to prevent repeated calls and multithreading issues
	self.constructingField = self:constructing()
	local valid = false
	local block = self.block
	local rules = Vars.state.rules

	if self.payload ~= nil then
		local payload = self.payload
		--check if offloading
		if not self:hasUpgrade(payload.unit.type) then
			self:moveOutPayload()
		elseif self:moveInPayload() then --update progress
			if self.efficiency > 0 then
				valid = true
				self.progressField =
					f32(self.progressField + f32(self:edelta() * Rules.unitBuildSpeed(rules, self.team)))
			end

			--upgrade the unit
			if self.progressField >= block.constructTime then
				payload.unit = self:upgrade(payload.unit.type):create(payload.unit.team)
				local unit = payload.unit

				if unit:isCommandable() then
					if self.commandPos ~= nil then
						unit:command():commandPosition(self.commandPos)
					end
					--this already checks if it is a valid command for the unit type
					unit:command():command(
						if self.command == nil and unit.type.defaultCommand ~= nil
							then unit.type.defaultCommand
							else self.command
					)
				end

				block.createSound:at(self, f32(1 + Mathf.range(f32(0.06))), block.createSoundVolume)
				self.progressField = math.fmod(self.progressField, 1)
				Effect.shake(2, 3, self)
				Fx.producesmoke:at(self)
				self:consume()
				Events.fire(EventType.UnitCreateEvent.new(payload.unit, self))
			end
		end
	end

	self.speedScl = Mathf.lerpDelta(self.speedScl, Mathf.num(valid), f32(0.05))
	self.time = f32(self.time + f32(f32(self:edelta() * self.speedScl) * Rules.unitBuildSpeed(rules, self.team)))
end

function ReconstructorBuild.sense(self: ReconstructorBuild, sensor: any): number
	if sensor == LAccess.progress then
		return Mathf.clamp(self:fraction())
	end
	if sensor == LAccess.itemCapacity then
		return Mathf.round(f32(self.block.itemCapacity * Rules.unitCost(Vars.state.rules, self.team)))
	end
	return UnitBuild.sense(self, sensor)
end

-- It rests while it has no unit (Idle.luau).
function ReconstructorBuild.idleFor(self: ReconstructorBuild): number
	if
		getmetatable(self :: any).updateTile ~= ReconstructorBuild.updateTile
		or not self.enabled
		or self.payload ~= nil
		or self.constructingField
		or self.efficiency > 0
	then
		return 0
	end
	return Idle.steady(self)
end

function ReconstructorBuild.catchUp(self: ReconstructorBuild, idle: any, from: number, to: number)
	self.speedScl = Idle.lerps(idle, self.speedScl, 0, f32(0.05), from, to)
end

function ReconstructorBuild.shouldConsume(self: ReconstructorBuild): boolean
	return self.constructingField and self.enabled and self.team:activateUnitFactories()
end

function ReconstructorBuild.config(self: ReconstructorBuild): any?
	return self.command
end

function ReconstructorBuild.unit(self: ReconstructorBuild): any?
	if self.payload == nil then
		return nil
	end

	local t = self:upgrade(self.payload.unit.type)
	return if t ~= nil and (t:unlockedNowHost() or self.team:isAI()) then t else nil
end

function ReconstructorBuild.constructing(self: ReconstructorBuild): boolean
	return self.payload ~= nil and self:hasUpgrade(self.payload.unit.type)
end

function ReconstructorBuild.hasUpgrade(self: ReconstructorBuild, unitType: any): boolean
	local t = self:upgrade(unitType)
	return t ~= nil and (t:unlockedNowHost() or self.team:isAI()) and not unitType:isBanned()
end

function ReconstructorBuild.upgrade(self: ReconstructorBuild, unitType: any): any?
	local r = self.block.upgrades:find(function(u: any): boolean
		return u[1] == unitType
	end)
	return if r == nil then nil else r[2]
end

function ReconstructorBuild.version(_self: ReconstructorBuild): number
	return 3
end

function ReconstructorBuild.write(self: ReconstructorBuild, write: any)
	UnitBuild.write(self, write)

	write:f(self.progressField)
	TypeIO.writeVecNullable(write, self.commandPos)
	TypeIO.writeCommand(write, self.command)
end

function ReconstructorBuild.read(self: ReconstructorBuild, read: any, revision: number)
	UnitBuild.read(self, read, revision)

	if revision >= 1 then
		self.progressField = read:f()
	end

	if revision >= 2 then
		self.commandPos = TypeIO.readVecNullable(read)
	end

	if revision >= 3 then
		self.command = TypeIO.readCommand(read)
	end
end

-- Whether x is a Reconstructor: its class, or a superclass of its class, is Reconstructor.
function Reconstructor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Reconstructor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Reconstructor
