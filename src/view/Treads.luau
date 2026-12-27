--!strict
-- Rodustry: original file (GPL-3.0).
-- The steps of an insect on a client whose legs nobody looks at: a crowd's are drawn from its type's sheet (src/view/Strides), by how far each
-- has walked. LegsComp.update works out in every update where each foot and each joint is, which is most of what an insect costs. While the sheet
-- shows them, step() only counts how far it has walked, turns its legs with its way, and has each foot that comes down do so where upstream's
-- would: there it raises dust and is heard.
--
-- Whoever draws an insect's own legs (UnitType.drawLegs) or takes it apart (LegsComp.destroy) calls ready() first, which is the unit's `asksLegs`
-- meanwhile. From then on it has upstream's update, until the sheet shows it again (sheeted).
--
-- An insect that has more to its steps has upstream's update always: one that stands over something deep, that hurts what it treads on, that walks in place,
-- or whose legs are straightened or don't turn by themselves.
local Angles = require("../core/arc/math/Angles")
local Footfall = require("../core/entities/Footfall") :: any
local LegsComp = require("../core/entities/comp/LegsComp") :: any
local Mathf = require("../core/arc/math/Mathf")
local Num = require("../core/java/Num")
local Time = require("../core/arc/util/Time") :: any

local Treads = {}

-- Whether any insect has the short step. It can change while the game runs.
Treads.on = true

-- So many ticks have each joint be where it belongs.
local LONG = 1000
-- ready() has a step for so many ticks, and no more than MOST.
local PACE, MOST = 2, 16

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

-- Whether a type's steps are no more than step() knows, by type.
local plain: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function isPlain(kind: any): boolean
	local is = plain[kind]
	if is == nil then
		is = kind.legSplashDamage <= 0
			and kind.legStraightness <= 0
			and not kind.legContinuousMove
			and not kind.lockLegBase
		plain[kind] = is
	end
	return is
end

-- A picture has the unit's legs from its sheet.
function Treads.sheeted(unit: any)
	if not unit.sheeted and Treads.on and isPlain(unit.type) then
		unit.sheeted = true
	end
end

local function yes(): boolean
	return true
end

-- Its own legs are asked for: it walks its last round again in one go, by upstream's update, without a sound. Legs that step() never had are as
-- LegsComp.update left them, and nobody calls this.
function Treads.ready(unit: any)
	unit.sheeted, unit.asksLegs = nil, nil
	local kind = unit.type
	local x, y, dx, dy, rotation, length = unit.x, unit.y, unit.deltaX, unit.deltaY, unit.baseRotation, unit.totalLength
	local delta, far = Time.delta, math.sqrt(dx * dx + dy * dy)
	local stands = far <= 0.001
	if stands then
		dx, dy, far = math.cos(math.rad(rotation)), math.sin(math.rad(rotation)), 1
	end
	local round = unit.moveSpace * math.max(Num.idiv(kind.legCount, kind.legGroupSize), 2)
	local ticks = round / (if stands then math.max(kind.speed, 0.01) else far / math.max(delta, 0.01))
	local steps = math.clamp(math.ceil(ticks / PACE), 4, MOST)
	local stepX, stepY = dx / far * round / steps, dy / far * round / steps
	-- Its steps make no dust and no sound for a team that doesn't see it.
	unit.inFogTo = yes
	Time.delta, unit.deltaX, unit.deltaY, unit.totalLength = ticks / steps, stepX, stepY, length - round
	for left = steps - 1, 0, -1 do
		unit.x, unit.y, unit.baseRotation = x - stepX * left, y - stepY * left, rotation
		LegsComp.update(unit)
	end
	unit.x, unit.y, unit.baseRotation, unit.totalLength = x, y, rotation, length
	if stands then
		-- They have come to rest since.
		Time.delta, unit.deltaX, unit.deltaY = LONG, 0, 0
		LegsComp.update(unit)
		unit.deltaX, unit.deltaY = 0, 0
	else
		unit.deltaX, unit.deltaY = dx, dy
	end
	Time.delta, unit.inFogTo = delta, nil
end

-- A foot comes down: where LegsComp.update has it go to.
local function land(unit: any, i: number)
	local kind, leg = unit.type, unit.legs[i + 1]
	local count, ahead = kind.legCount, unit.moveSpace * 0.85 * kind.legForwardScl
	local radians = (unit.baseRotation + 360 / count * i + 180 / count) * Mathf.degreesToRadians
	local reach = kind.legBaseOffset + kind.legLength * kind.legLengthScl
	local way = Mathf.angle(unit.deltaX, unit.deltaY) * Mathf.degreesToRadians
	leg.base:set(
		f32(unit.x + math.cos(radians) * reach + math.cos(way) * ahead),
		f32(unit.y + math.sin(radians) * reach + math.sin(way) * ahead)
	)
	-- Until ready() no joint is further off than its foot.
	leg.joint:set(leg.base)
	Footfall.lands(unit, leg)
end

-- LegsComp.update for one that the sheet shows. False if it has to have that.
function Treads.step(unit: any): boolean
	local kind, legs = unit.type, unit.legs
	local count = #legs
	-- Over something deep it counts how many of its feet stand on that: by those it drowns.
	if not Treads.on or count ~= kind.legCount or not (unit.moveSpace > 0) or unit:floorOn():isDeep() then
		if unit.asksLegs then
			Treads.ready(unit)
		end
		unit.sheeted = nil
		return false
	end
	unit.asksLegs = Treads.ready
	local dx, dy = unit.deltaX, unit.deltaY
	local far = f32(math.sqrt(dx * dx + dy * dy))
	unit.lastDeepFloor = nil
	if far <= f32(0.001) then
		return true
	end
	unit.baseRotation = Angles.moveToward(unit.baseRotation, Mathf.angle(dx, dy), kind.rotateSpeed)
	local total = f32(unit.totalLength + far)
	unit.totalLength = total
	local div, space, apart = math.max(Num.idiv(count, kind.legGroupSize), 2), unit.moveSpace, kind.legPairOffset
	for i = 0, count - 1 do
		local leg = legs[i + 1]
		local group = (total + i * apart) / space // 1 % div
		if leg.group ~= group then
			-- It was in the air until now.
			local lands = i % div == leg.group
			leg.group = group
			if lands then
				land(unit, i)
			end
		end
	end
	return true
end

return Treads
