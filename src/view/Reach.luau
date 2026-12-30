--!strict
-- Rodustry: original file (GPL-3.0).
-- Whether anything that a unit draws can be in view. Upstream draws a unit whose clip size is (EntityGroup.draw), which is at
-- least twice its image's width in pixels, as a dagger's is 96 units for one of 8. So many a unit around the view is drawn for
-- nothing.
--
-- of(type) is how far from the unit's place its sprites reach at most: its body, its weapons as far back as they recoil, its
-- walk's sway, its shadow. A legged unit's feet stand where they stand, so a box around them is looked at. A unit that draws
-- something else (a beam, a shield, a trail, a status that draws, parts that move) is always seen.
--
-- In a world that has light, a unit's shines further than its sprites reach. One of which no sprite can be in view gives its light
-- all the same, just where and when it would as it draws itself.
local Ability = require("../core/entities/abilities/Ability") :: any
local Core = require("../core/arc/Core") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Rect = require("../core/arc/math/geom/Rect") :: any
local StatusEffect = require("../core/type/StatusEffect") :: any
local UnitType = require("../core/type/UnitType") :: any
local Vars = require("../core/Vars") :: any
local Vec2 = require("../core/arc/math/geom/Vec2") :: any
local Weapon = require("../core/type/Weapon") :: any

local Reach = {}

-- A little more, for rounding, and so that a shadow that fades as a unit walks has done so before it is seen.
local SPARE = 8

type Known = { atlas: any, scale: number, reach: number?, legs: number }

local known: { [any]: Known } = setmetatable({}, { __mode = "k" }) :: any
local view = Rect.new()
local sway = Vec2.new()

-- Half the diagonal of a region as it is drawn.
local function half(region: any): number
	return if region == nil then 0 else math.sqrt(region.width ^ 2 + region.height ^ 2) * region:scl() / 2
end

local function reachOf(kind: any): number?
	if
		getmetatable(kind) ~= UnitType
		or kind.parts.size > 0
		or kind.trailLength > 0
		or kind.segments > 0
		or #kind.treadRects > 0
	then
		return nil
	end
	for _, ability in kind.abilities do
		if ability.draw ~= Ability.draw then
			return nil
		end
	end
	local region = kind.region
	local body = math.max(half(region), half(kind.outlineRegion), half(kind.cellRegion), half(kind.baseRegion))
	-- Its soft shadow is a square, 1.6 times as wide.
	body = math.max(
		body,
		math.max(region.width, region.height) * region:scl() * math.abs(kind.softShadowScl) * 1.6 / math.sqrt(2)
	)
	-- Its shadow, when it flies as high as it can.
	local height = if kind.flying or kind.canBoost then math.max(1, kind.shadowElevation) else kind.shadowElevation
	local fall = math.sqrt(UnitType.shadowTX ^ 2 + UnitType.shadowTY ^ 2) * height * math.abs(kind.shadowElevationScl)
	body = math.max(body, half(kind.shadowRegion) + fall)
	-- A mech's leg, a step out, or drawn in.
	body = math.max(body, half(kind.legRegion) + math.abs(kind.mechStride) + 2 * math.sqrt(2))
	for i = 0, kind.engines.size - 1 do
		local engine = kind.engines:get(i)
		if rawget(engine, "draw") ~= nil or getmetatable(engine) ~= UnitType.UnitEngine then
			return nil
		end
		body = math.max(body, math.sqrt(engine.x ^ 2 + engine.y ^ 2) + engine.radius * 1.25 * math.sqrt(2))
	end
	for _, weapon in kind.weapons do
		if getmetatable(weapon) ~= Weapon or weapon.parts.size > 0 then
			return nil
		end
		local own = math.max(
			half(weapon.region),
			half(weapon.outlineRegion),
			half(weapon.cellRegion),
			half(weapon.heatRegion),
			weapon.shadow / math.sqrt(2)
		)
		body = math.max(body, math.sqrt(weapon.x ^ 2 + weapon.y ^ 2) + math.abs(weapon.recoil) + own)
	end
	return body + math.abs(kind.mechSideSway) + math.abs(kind.mechFrontSway) + SPARE
end

-- How far a leg's sprites reach from its foot, its joint and its base.
local function legsOf(kind: any): number
	local fall = math.sqrt(UnitType.shadowTX ^ 2 + UnitType.shadowTY ^ 2) * kind.shadowElevation
	return math.max(half(kind.footRegion) * 1.5 * math.sqrt(2), half(kind.footRegion) + fall)
		+ math.max(half(kind.jointRegion), half(kind.legRegion), half(kind.legBaseRegion))
		+ math.abs(kind.legExtension)
		+ SPARE
end

local function lookUp(kind: any): Known
	local one = known[kind]
	if one == nil or one.atlas ~= Core.atlas or one.scale ~= Draw.sclField then
		one = { atlas = Core.atlas, scale = Draw.sclField, reach = reachOf(kind), legs = legsOf(kind) }
		known[kind] = one
	end
	return one :: Known
end

-- Nil for what always counts as seen.
function Reach.of(kind: any): number?
	return lookUp(kind).reach
end

-- Whether one of a unit's statuses draws something. None of the game's does, and rain has every unit wet.
local function marked(unit: any): boolean
	if unit.statuses.size > 0 then
		for _, entry in unit.statuses do
			if entry.effect.draw ~= StatusEffect.draw then
				return true
			end
		end
	end
	return false
end

-- The box that a unit's sprites are in, or nil: its left, bottom, right and top.
function Reach.box(unit: any): (number?, number, number, number)
	local kind = unit.type
	local one = lookUp(kind)
	local reach = one.reach
	if
		reach == nil
		or not unit:isAdded()
		or unit.dead
		or unit.shieldAlpha > 0
		or unit.itemTime > 0.01
		or marked(unit)
		or (unit.payloads ~= nil and unit.payloads.size > 0)
		or unit:isPlayer()
		or unit:isLocal()
		or unit.lastActive ~= nil
		or unit:mining()
		or unit:activelyBuilding()
	then
		return nil, 0, 0, 0
	end
	local x, y = unit.x, unit.y
	local left, bottom, right, top = x - reach, y - reach, x + reach, y + reach
	local legs = unit.legs
	if legs ~= nil then
		local far = one.legs
		-- Where they are at the body.
		local hip = far
			+ math.abs(kind.legBaseOffset) * math.max(1, math.abs(kind.legStraightLength))
			+ half(kind.baseJointRegion)
		left, bottom = math.min(left, x - hip), math.min(bottom, y - hip)
		right, top = math.max(right, x + hip), math.max(top, y + hip)
		for _, leg in legs do
			local foot, joint = leg.base, leg.joint
			left = math.min(left, foot.x - far, joint.x - far)
			bottom = math.min(bottom, foot.y - far, joint.y - far)
			right = math.max(right, foot.x + far, joint.x + far)
			top = math.max(top, foot.y + far, joint.y + far)
		end
	end
	return left, bottom, right, top
end

-- What UnitType.draw does about the light of a unit that isn't drawn.
local function light(unit: any)
	if unit:inFogTo(Vars.player.team) then
		return
	end
	local kind, x, y = unit.type, unit.x, unit.y
	if unit.components.MechComp then
		kind:sway(unit, sway)
		unit:trns(sway.x, sway.y)
	end
	kind:drawLight(unit)
	unit.x, unit.y = x, y
end

-- Whether what comes and goes by itself isn't drawn: effects and weather. A host sets it for a picture that stands behind a dialog.
Reach.plain = false

-- DrawList.sees: whether an entity is to be drawn, of those that EntityGroup.draw found.
function Reach.sees(entity: any): boolean
	if entity.mounts == nil then
		return not (Reach.plain and (entity.effect ~= nil or entity.weather ~= nil))
	end
	-- Most are well inside, which needs no more.
	Core.camera:bounds(view)
	local x, y = entity.x, entity.y
	if x > view.x and y > view.y and x < view.x + view.width and y < view.y + view.height then
		return true
	end
	local left, bottom, right, top = Reach.box(entity)
	if
		left == nil
		or not (right < view.x or top < view.y or left > view.x + view.width or bottom > view.y + view.height)
	then
		return true
	end
	if Vars.state.rules.lighting then
		light(entity)
	end
	return false
end

return Reach
