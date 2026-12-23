--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/BuildTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the data, setStats, init up to the unit type, and the building; no unit type or drawing.

-- A turret that builds: its building holds a fake unit doing the building, and its init makes that unit's type.
--
-- The translation: heatColor's a(0.9) is Color's aFloat beside its a field. In the building, the fields that share a
-- method's name are unitField and warmupField, and the float rotation is BaseTurretBuild's rotationField.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The unit type init makes (upstream's 70th unit, turret-unit-<name>, whose constructor is
--     BlockUnitUnit's create): it comes with the units (M9), so init errors there, after BaseTurret's
--     init has run, and afterPatch errors while there is no unit type to sync.
--   - Rendering: icons, the building's draw, and the two regions (they stay nil, as every block's do).
local BaseTurret = require("./turrets/BaseTurret")
local BlockGroup = require("../../meta/BlockGroup")
local Build = require("../../Build")
local BuildPlan = require("../../../entities/units/BuildPlan")
local ControlBlock = require("../ControlBlock")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BuildTurret = setmetatable({}, BaseTurret)
BuildTurret.__index = BuildTurret

export type BuildTurret = any

local function notPorted(what: string): never
	error(`BuildTurret: not yet ported ({what})`, 3)
end

-- Required on first use: TypeIO's modules reach the blocks.
local function typeIO(): any
	return (require :: any)("../../../io/TypeIO")
end

function BuildTurret.construct(self: BuildTurret, name: string)
	BaseTurret.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	self.timerTarget2 = self.timers
	self.timers += 1
	self.targetInterval = 15

	-- TextureRegions load finds: rendering.
	self.baseRegion = nil
	self.glowRegion = nil
	self.buildSpeed = 1
	self.buildBeamOffset = 5
	-- created in init() - do not assign or edit this manually, edit buildSpeed and other fields instead
	self.unitType = nil
	self.elevation = -1
	self.heatColor = Pal.accent:cpy():aFloat(f32(0.9))

	self.group = BlockGroup.turrets
	self.sync = false
	self.rotateSpeed = 10
	self.suppressable = true
end

function BuildTurret.new(name: string): BuildTurret
	local self = setmetatable({}, BuildTurret)
	BuildTurret.construct(self, name)
	return self
end

function BuildTurret.init(self: BuildTurret)
	BaseTurret.init(self)

	if self.elevation < 0 then
		self.elevation = f32(self.size / 2)
	end

	-- Upstream then makes the unit type (turret-unit-<name>, BlockUnitUnit's create as its constructor):
	-- not yet ported (units, M9), so this init stops here rather than leaving unitType quietly nil.
	return notPorted("units")
end

function BuildTurret.afterPatch(self: BuildTurret)
	if self.unitType == nil then
		return notPorted("units")
	end
	BaseTurret.afterPatch(self)
	self.unitType.rotateSpeed = self.rotateSpeed
	self.unitType.buildBeamOffset = self.buildBeamOffset
	self.unitType.buildRange = self.range
	self.unitType.buildSpeed = self.buildSpeed
end

function BuildTurret.setStats(self: BuildTurret)
	BaseTurret.setStats(self)

	self.stats:addPercent(Stat.buildSpeed, self.buildSpeed)
end

function BuildTurret.icons(self: BuildTurret): { any }
	return { self.baseRegion, self.region }
end

-- Upstream's inner class BuildTurretBuild (ControlBlock, RotBlock).
local BaseTurretBuild: any = BaseTurret.BaseTurretBuild
local BuildTurretBuild: any = setmetatable({}, BaseTurretBuild)
BuildTurretBuild.__index = BuildTurretBuild
BuildTurret.BuildTurretBuild = BuildTurretBuild
BuildTurret.buildClass = BuildTurretBuild
BuildTurretBuild[ControlBlock :: any] = true
BuildTurretBuild.isControlled = ControlBlock.isControlled

-- Java's `build instanceof ConstructBuild`. Required on use: ConstructBlock reaches the blocks.
local function isConstructBuild(build: any): boolean
	return build ~= nil and BaseTurretBuild.instanceOf(build, (require :: any)("../ConstructBlock").ConstructBuild)
end

function BuildTurretBuild.construct(self: any, block: any)
	BaseTurretBuild.construct(self, block)
	self.unitField = block.unitType:create(self.team)
	self.following = nil
	self.lastPlan = nil
	self.warmupField = 0

	self.unitField.rotation = 90
end

function BuildTurretBuild.canControl(_self: any): boolean
	return true
end

function BuildTurretBuild.buildRotation(self: any): number
	return self.unitField.rotation
end

function BuildTurretBuild.unit(self: any): any
	--make sure stats are correct
	self.unitField:setTile(self)
	self.unitField:setTeam(self.team)
	return self.unitField
end

-- Takes the first of the team's destroyed blocks it can build, and moves it to the back for the next builder.
local function findPlan(self: any)
	local unit, team, rules = self.unitField, self.team, (Vars :: any).state.rules
	local blocks = team:data().plans
	for i = 0, blocks.size - 1 do
		local block = blocks:get(i)
		if self:within(f32(block.x * Vars.tilesize), f32(block.y * Vars.tilesize), self.block.range) then
			local btype = block.block

			if
				Build.validPlace(btype, unit.team, block.x, block.y, block.rotation)
				and (
					rules.infiniteResources
					or team:rules().infiniteResources
					or team:items():has(btype.requirements, rules.buildCostMultiplier)
				)
			then
				unit:addBuild(BuildPlan.new(block.x, block.y, block.rotation, block.block, block.config))
				--shift build plan to tail so next unit builds something else
				blocks:addLast(blocks:removeIndex(i))
				self.lastPlan = block
				break
			end
		end
	end
end

-- Follows a unit that is building within the turret's range.
local function findFollowing(self: any)
	local range = self.block.range
	local Units = (require :: any)("../../../entities/Units")
	self.following = nil
	Units.nearby(self.team, self.x, self.y, range, function(u: any)
		if self.following ~= nil then
			return
		end

		if u:canBuild() and u:activelyBuilding() then
			local plan = u:buildPlan()

			local build = (Vars :: any).world:build(plan.x, plan.y)
			if isConstructBuild(build) and self:within(build, range) then
				self.following = u
			end
		end
	end)
end

function BuildTurretBuild.updateTile(self: any)
	local unit, block, team = self.unitField, self.block, self.team
	unit:setTile(self)
	unit:setTeam(team)

	--only cares about where the unit itself is looking
	self.rotationField = unit.rotation

	if unit:activelyBuilding() then
		unit:lookAt(self:angleTo(unit:buildPlan()))
	end

	if self:checkSuppression() then
		self.potentialEfficiency = 0
		self.efficiency = 0
	end

	unit.buildSpeedMultiplier = f32(self.potentialEfficiency * self.timeScale)
	unit.speedMultiplier = f32(self.potentialEfficiency * self.timeScale)

	self.warmupField =
		Mathf.lerpDelta(self.warmupField, if unit:activelyBuilding() then self.efficiency else 0, f32(0.1))

	if not self:isControlled() then
		unit.updateBuilding = true

		if self.following ~= nil then
			local following = self.following
			--validate follower
			if not following:isValid() or not following:activelyBuilding() then
				self.following = nil
				unit.plans:clear()
			else
				--set to follower's first build plan, whatever that is
				unit.plans:clear()
				unit.plans:addFirst(following:buildPlan())
				self.lastPlan = nil
			end
		elseif unit:buildPlan() == nil and self:timer(block.timerTarget, block.targetInterval) then --search for new stuff
			findPlan(self)

			--still not building, find someone to mimic
			if unit:buildPlan() == nil then
				findFollowing(self)
			end
		elseif unit:buildPlan() ~= nil then --validate building
			local req = unit:buildPlan()

			--clear break plan if another player is breaking something
			if not req.breaking and self:timer(block.timerTarget2, 30) then
				for _, player in team:data().players do
					if
						player:isBuilder()
						and player:unit():activelyBuilding()
						and player:unit():buildPlan():samePos(req)
						and player:unit():buildPlan().breaking
					then
						unit.plans:removeFirst()
						--remove from list of plans
						team:data().plans:removeBoolf(function(p: any): boolean
							return p.x == req.x and p.y == req.y
						end)
						return
					end
				end
			end

			local valid = not (self.lastPlan ~= nil and self.lastPlan.removed)
			if valid then
				local tile = req:tile()
				if tile ~= nil and isConstructBuild(tile.build) and tile.build.current == req.block then
					valid = true
				elseif req.breaking then
					valid = Build.validBreak(unit.team, req.x, req.y)
				else
					valid = Build.validPlace(req.block, unit.team, req.x, req.y, req.rotation)
				end
			end

			if not valid then
				--discard invalid request
				unit.plans:removeFirst()
				self.lastPlan = nil
			end
		end
	else --is being controlled, forget everything
		self.following = nil
		self.lastPlan = nil
	end

	--please do not commit suicide
	unit.plans:removeBoolf(function(b: any): boolean
		return b:build() == self
	end)

	unit:updateBuildLogic()
end

function BuildTurretBuild.shouldConsume(self: any): boolean
	return self.unitField.plans.size > 0 and not self:isHealSuppressed()
end

function BuildTurretBuild.draw(self: any)
	local block, x, y = self.block, self.x, self.y
	local angle = self.rotationField - 90
	Draw.rect(block.baseRegion, x, y)
	Draw.color()

	Draw.z(Layer.turret)

	Drawf.shadow(block.region, x - block.elevation, y - block.elevation, angle)
	Draw.rect(block.region, x, y, angle)

	if block.glowRegion:found() then
		Drawf.additive(block.glowRegion, block.heatColor, self.warmupField, x, y, angle, Layer.turretHeat)
	end

	if self.efficiency > 0 then
		self.unitField:drawBuilding()
	end
end

function BuildTurretBuild.warmup(self: any): number
	return self.warmupField
end

function BuildTurretBuild.write(self: any, write: any)
	BaseTurretBuild.write(self, write)
	write:f(self.rotationField)
	--TODO queue can be very large due to logic?
	typeIO().writePlans(write, self.unitField.plans:toArray())
end

function BuildTurretBuild.read(self: any, read: any, revision: number)
	BaseTurretBuild.read(self, read, revision)
	self.rotationField = read:f()
	self.unitField.rotation = self.rotationField
	self.unitField.plans:clear()
	local reqs = typeIO().readPlans(read)
	if reqs ~= nil then
		for _, req in reqs do
			self.unitField.plans:add(req)
		end
	end
end

function BuildTurretBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.buildX or sensor == LAccess.buildY then
		return self.unitField:sense(sensor)
	end
	return BaseTurretBuild.sense(self, sensor)
end

function BuildTurretBuild.senseObject(self: any, sensor: any): any
	if sensor == LAccess.building or sensor == LAccess.breaking then
		return self.unitField:senseObject(sensor)
	end
	return BaseTurretBuild.senseObject(self, sensor)
end

-- Whether x is a BuildTurret: its class, or a superclass of its class, is BuildTurret.
function BuildTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BuildTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BuildTurret
