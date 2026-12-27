--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/TargetDummy.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: turrets that aim at its unit are told of its new team (Marks.lost).

-- Tethers an invulnerable dummy unit and reports the damage per second it takes: a DPS meter for
-- testing turrets.
--
-- The translation:
--   - int[].class, the config key, is Block.INT_ARRAY (Block's header). The config is a Luau array:
--     Java's config[0] to config[4] are config[1] to config[5]. A config of any other length is
--     ignored, upstream's rule.
--   - The static maxDummySize is a module field, as statics are.
--   - unitType reads UnitTypes.dummy at construction, upstream's field initializer: a hand-made
--     dummy before a content build has none, as Door's effects read Fx the same way.
local Bar = require("../../../ui/Bar")
local Call = require("../../../gen/Call")
local Pal = require("../../../graphics/Pal")
local StatUnit = require("../../meta/StatUnit")
local Styles: any = require("../../../ui/Styles")
local TextField: any = require("../../../arc/scene/ui/TextField")
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Core: any = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Fx = require("../../../content/Fx")
local Layer = require("../../../graphics/Layer")
local Marks = require("../../../entities/Marks")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Strings = require("../../../arc/util/Strings")
local Team = require("../../../game/Team")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local UnitTetherBlock = require("../UnitTetherBlock")
local UnitTypes = require("../../../content/UnitTypes")
local Vars = require("../../../Vars")

local f32 = Num.f32

-- Float.MAX_VALUE
local FLOAT_MAX = 3.4028234663852886e38

local TargetDummy = setmetatable({}, Block)
TargetDummy.__index = TargetDummy

export type TargetDummy = any

TargetDummy.maxDummySize = 30

-- The entity groups, required on first use.
local function groups(): any
	return (require :: any)("../../../gen/Groups")
end

function TargetDummy.construct(self: TargetDummy, name: string)
	Block.construct(self, name)
	self.dpsUpdateTime = self.timers
	self.timers += 1
	self.unitType = UnitTypes.dummy
	self.pullScale = f32(0.33)
	self.emptyStr = "---"
	self.tetherEnd = nil
	self.tether = nil
	self.previewRegion = nil

	self.update = true
	self.alwaysUpdateInUnits = true
	self.configurable = true
	self.logicConfigurable = true
	self.underBullets = true
	self.targetable = false
	self.allowedInPayloads = false
	self.canOverdrive = false
	self.saveConfig = true

	self:config(Block.INT_ARRAY, function(tile: any, config: { number })
		if #config ~= 5 then --invalid, must have 5 values exactly
			return
		end
		tile.unitTeam = tile.team
		if config[1] == 1 then
			tile.unitTeam = Team.get(tile:dummyTeam())
		end
		tile.boosting = config[2] == 1
		tile.unitArmor = Mathf.clampInt(config[3], 0, 100000)
		tile.resetTime = config[4]
		tile.dummySize =
			Mathf.clamp(Num.intBitsToFloat(config[5]), f32(0.1), f32(TargetDummy.maxDummySize * Vars.tilesize))
		if tile.dummySize ~= tile.dummySize or tile.dummySize == math.huge or tile.dummySize == -math.huge then
			tile.dummySize = 8
		end
	end)
end

function TargetDummy.new(name: string): TargetDummy
	local self = setmetatable({}, TargetDummy)
	TargetDummy.construct(self, name)
	return self
end

function TargetDummy.icons(self: TargetDummy): { any }
	return { self.previewRegion }
end

function TargetDummy.setBars(self: TargetDummy)
	Block.setBars(self)
	self:removeBar("health")

	self:addBar("dps", function(entity: any): any
		return Bar.new(function(): string
			return entity:displayDPS(false)
		end, function(): any
			return Pal.ammo
		end, function(): number
			return f32(1 - f32(entity.reset / entity.resetTime))
		end)
	end)
end

function TargetDummy.drawDefaultPlanRegion(self: TargetDummy, plan: any, list: any)
	Block.drawDefaultPlanRegion(self, plan, list)

	Draw.rect(self.unitType.fullIcon, plan:drawx(), plan:drawy())
end

-- Upstream's inner class TargetDummyBuild (UnitTetherBlock).
local TargetDummyBuild: any = setmetatable({}, Building)
TargetDummyBuild.__index = TargetDummyBuild
TargetDummy.TargetDummyBuild = TargetDummyBuild
TargetDummy.buildClass = TargetDummyBuild
TargetDummyBuild[UnitTetherBlock :: any] = true

function TargetDummyBuild.construct(self: any, block: any)
	Building.construct(self, block)
	--needs to be "unboxed" after reading, since units are read after buildings.
	self.readUnitId = -1
	self.unit = nil
	self.resetTime = 120
	self.total = 0
	self.reset = self.resetTime
	self.time = 0
	self.dummySize = 12
	self.dps = 0
	self.totalDisplay = 0
	self.timeDisplay = 0
	self.hits = 0
	self.hitsDisplay = 0
	self.boosting = false
	self.unitArmor = 0
	self.unitTeam = Team.derelict
end

function TargetDummyBuild.canPickup(_self: any): boolean
	return false
end

function TargetDummyBuild.created(self: any)
	if self.unitTeam == Team.derelict then
		self.unitTeam = self.team
	end
end

function TargetDummyBuild.updateTile(self: any)
	local block = self.block
	local net: any = (Vars :: any).net
	--unit was lost/destroyed somehow
	if self.unit ~= nil and (self.unit.dead or not self.unit:isAdded()) then
		self.unit = nil
	end

	if self.readUnitId ~= -1 then
		self.unit = groups().unit:getByID(self.readUnitId)
		if self.unit ~= nil or not net:client() then
			self.readUnitId = -1
		end
	end

	if self.unitTeam == Team.derelict then
		self.unitTeam = self.team
	end

	if self.unit == nil then
		if not net:client() then
			local unit = block.unitType:create(self.team)
			self.unit = unit
			-- instanceof TargetDummyUnit, the class with this component.
			if unit.components.TargetDummyComp then
				unit.building = self
			end
			unit:set(self.x, self.y)
			unit.rotation = 90
			unit:add()
			Call.unitTetherBlockSpawned(self.tile, unit.id)
		end
	end

	local unit = self.unit
	if unit ~= nil then
		unit:updateBoosting(self.boosting)
		unit.armor = self.unitArmor
		if unit.team ~= self.unitTeam then
			-- turrets that rest while they aim at it (AimRest) may have to let go of it
			Marks.lost(unit)
		end
		unit.team = self.unitTeam
		unit.hitSize = self.dummySize

		--similar to impulseNet but does not factor in mass
		Tmp.v1:set(self):sub(unit):limit(f32(self:dst(unit) * block.pullScale))
		unit.vel:add(Tmp.v1)

		--manually move units to simulate velocity for remote players
		if unit:isRemote() then
			unit:move(Tmp.v1)
		end

		if unit:moving() then
			unit:lookAt(unit.vel:angle())
		end
	end

	self.time = f32(self.time + Time.delta)
	self.reset = f32(self.reset + Time.delta)

	if self:timer(block.dpsUpdateTime, 20) then
		self.dps = f32(f32(self.total / self.time) * 60)
		self.totalDisplay = self.total
		self.timeDisplay = f32(self.time / 60)
		self.hitsDisplay = self.hits
	end

	if self.reset >= self.resetTime then
		self.total = 0
		self.time = 0
		self.dps = 0
		self.hits = 0
	end
end

function TargetDummyBuild.spawned(self: any, id: number)
	(Fx :: any).spawn:at(self.x, self.y)
	if (Vars :: any).net:client() then
		self.readUnitId = id
	end
end

function TargetDummyBuild.draw(self: any)
	Building.draw(self)

	local block, unit = self.block, self.unit
	if block.tether:found() and unit ~= nil then
		local unitType = block.unitType
		local z = if unit.elevation > 0.5
			then f32(unit.type.flyingLayer - f32(0.01))
			else f32(unitType.groundLayer + Mathf.clamp(f32(unitType.hitSize / 4000), 0, f32(0.01)))
		Draw.z(f32(z - f32(0.01)))
		Draw.color(self.team.color)
		Drawf.laser(block.tether, block.tetherEnd, self.x, self.y, unit.x, unit.y)
		Draw.color()
	end

	Draw.z(Layer.overlayUI)
	local text = `{self:displayDPS(true)}\n({self:displayTotal()})\n{self:displayHits()}`
	Drawf.text(text, self.x, self.y + block.size / (2.5 * 2), self.team.color, block.size / 2.5)
end

function TargetDummyBuild.drawSelect(self: any)
	Drawf.square(self.x, self.y, self.dummySize / Mathf.sqrt2 - 1, 0, self.team.color)
end

function TargetDummyBuild.displayDPS(self: any, round: boolean): string
	local shown: any = self.block.emptyStr
	if self.time > 0 then
		if not round then
			shown = Strings.autoFixed(f32(f32(self.total / self.time) * 60), 2)
		elseif self.dps > 0 then
			shown = Mathf.round(self.dps)
		end
	end
	return Core.bundle:format("bar.dps", { shown })
end

function TargetDummyBuild.displayTotal(self: any): string
	if self.time > 0 then
		return Core.bundle:format(
			"bar.damagetimetotal",
			{ Mathf.round(self.totalDisplay), Strings.autoFixed(self.timeDisplay, 2) } :: { any }
		)
	end
	local empty = self.block.emptyStr
	return Core.bundle:format("bar.damagetimetotal", { empty, empty })
end

function TargetDummyBuild.displayHits(self: any): string
	return Core.bundle:format("bar.hits", { if self.time > 0 then self.hitsDisplay else self.block.emptyStr })
end

function TargetDummyBuild.collide(_self: any, _other: any): boolean --Hit the unit, not the building
	return false
end

function TargetDummyBuild.collision(_self: any, _other: any): boolean --Hit the unit, not the building
	return false
end

function TargetDummyBuild.dummyHit(self: any, damage: number)
	self.reset = 0
	self.total = f32(self.total + damage)
	self.hits += 1
end

-- Upstream overrides damage(float) alone, so damage(float, boolean) goes on to the superclass's, which comes back here.
function TargetDummyBuild.damage(self: any, amount: number, withEffect: boolean?)
	if withEffect ~= nil then
		Building.damage(self, amount, withEffect)
	end
	--just in case
end

function TargetDummyBuild.buildConfiguration(self: any, root: any)
	root
		:tableCons(function(t)
			local filters, parseInt, parseFloat = TextField.TextFieldFilter, Strings.parseInt, Strings.parseFloat
			t:background(Styles.black6)
			t:defaults():left()

			t:check(Core.bundle:get("rules.enemyteam"), self.unitTeam ~= self.team, function(b)
				self:configureInt(0, Mathf.num(b))
			end)
				:colspan(3)
				:row()
			t:check(Core.bundle:get("stat.flying"), self.boosting, function(b)
				self:configureInt(1, Mathf.num(b))
			end)
				:colspan(3)
				:row()
			t:add(Core.bundle:get("stat.armor"))
			t:fieldFilter(tostring(Num.toInt(self.unitArmor)), filters.digitsOnly, function(s)
				self:configureInt(2, parseInt(s))
			end)
				:valid(function(val: string): boolean
					return parseInt(val, 2147483647) < 100000
				end)
				:width(200)
				:padLeft(8)
				:colspan(2)
				:row()
			t:add(Core.bundle:get("stat.resettime"))
			t:fieldFilter(Strings.autoFixed(f32(self.resetTime / 60), 2), filters.floatsOnly, function(s)
				self:configureInt(3, Num.toInt(f32(parseFloat(s) * 60)))
			end)
				:valid(Strings.canParsePositiveFloat)
				:padLeft(8)
				:growX()
			t:add(StatUnit.seconds:localized()):padLeft(8):row()
			t:add(Core.bundle:get("stat.hitsize"))
			t:fieldFilter(Num.floatToString(f32(self.dummySize / Vars.tilesize)), filters.floatsOnly, function(s)
				self:configureInt(4, Num.floatToIntBits(f32(parseFloat(s) * Vars.tilesize)))
			end)
				:valid(function(val: string): boolean
					local parsed = parseFloat(val, FLOAT_MAX)
					return parsed >= f32(0.1) and parsed <= TargetDummy.maxDummySize
				end)
				:padLeft(8)
				:growX()
			t:add(StatUnit.blocks:localized()):padLeft(8)
		end)
		:top()
		:grow()
		:margin(8)
end

--helper to send the rest of values, since config does not support arrays
function TargetDummyBuild.configureInt(self: any, index: number, value: number)
	local values = self:config()
	values[index + 1] = value
	self:configure(values)
end

function TargetDummyBuild.dummyTeam(self: any): number
	if self.unitTeam ~= self.team then --Return to own team
		return self.team.id
	end
	local waveTeam = Vars.state.rules.waveTeam
	return if self.team ~= waveTeam then waveTeam.id else (self.team.id % (#Team.all - 1)) + 1
end

function TargetDummyBuild.config(self: any): any
	--note: float[] is not supported in build 160
	return {
		Mathf.num(self.unitTeam ~= self.team),
		Mathf.num(self.boosting),
		Num.toInt(self.unitArmor),
		Num.toInt(self.resetTime),
		Num.floatToIntBits(self.dummySize),
	}
end

function TargetDummyBuild.write(self: any, write: any)
	Building.write(self, write)
	write:i(if self.unit == nil then -1 else self.unit.id)
	write:bool(self.boosting)
	write:f(self.unitArmor)
	write:f(self.resetTime)
	write:f(self.dummySize)
	write:i(self.unitTeam.id)
end

function TargetDummyBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.readUnitId = read:i()
	self.boosting = read:bool()
	self.unitArmor = read:f()
	self.resetTime = read:f()
	self.dummySize = read:f()
	self.unitTeam = Team.get(read:i())
end

-- Whether x is a TargetDummy: its class, or a superclass of its class, is TargetDummy.
function TargetDummy.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == TargetDummy then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return TargetDummy
