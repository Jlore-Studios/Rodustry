--!strict
-- Rodustry: original file (GPL-3.0).
-- What drives a Tower Defense enemy: it walks the path to its end and pays no attention to anything else. It neither
-- targets nor shoots. What it does on reaching the core is the mode's to say.
local AIController = require("../entities/units/AIController")
local Angles = require("../arc/math/Angles")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local TowerConfig = require("./TowerConfig")
local TowerPath = require("./TowerPath")
local UnitComp = require("../entities/comp/UnitComp")
local Vec2 = require("../arc/math/geom/Vec2")
local VelComp = require("../entities/comp/VelComp")

local f32 = Num.f32
-- What VelComp.moving asks, squared.
local MOVING = f32(0.01)

local PathAI = setmetatable({}, AIController) :: any
PathAI.__index = PathAI

-- reached(unit) is called at each update while the unit is within `margin` of the path's end, besides its own size.
function PathAI.new(
	path: TowerPath.TowerPath,
	config: TowerConfig.TowerConfig,
	margin: number,
	reached: (unit: any) -> ()
): any
	local self: any = setmetatable({}, PathAI)
	AIController.construct(self)
	self.path = path
	self.config = config
	self.margin = margin
	self.reached = reached
	-- How far along the path the unit is. How far it was when it last got on, and how long ago that is.
	self.along = 0
	self.mark = 0
	self.stuck = 0
	self.ahead = Vec2.new()
	-- the run of the path that it is on
	self.run = 1
	return self
end

function PathAI.instanceOf(x: any): boolean
	return AIController.isA(x, PathAI)
end

@native
function PathAI.updateTargeting(_self: any) end

-- By class: whether its units move and turn as UnitComp and VelComp have it.
local plain: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function isPlain(class: any): boolean
	local known = plain[class]
	if known == nil then
		known = class.moving == VelComp.moving
			and class.lookAt == UnitComp.lookAt
			and class.movePref == UnitComp.movePref
			and class.speed == UnitComp.speed
		plain[class] = known
	end
	return known
end

@native
function PathAI.updateMovement(self: any)
	local unit, path, config = self.unit, self.path, self.config
	local x, y = unit.x, unit.y

	-- Only the stretch just ahead counts, or a push across to the path's next pass would be a short cut.
	local run = path:run(self.along, self.run)
	local along = math.max(self.along, (path:nearest(x, y, self.along, self.along + config.lookAhead, run)))
	self.along, self.run = along, run
	if along - self.mark >= config.stuckDistance then
		self.mark = along
		self.stuck = 0
	else
		self.stuck += Time.delta
		if self.stuck >= config.stuckTicks then
			self.stuck = 0
			unit:set(path:point(along))
			x, y = unit.x, unit.y
		end
	end

	local reach = self.margin + unit.hitSize / 2
	if along + reach >= path.length then
		local endX, endY = path:point(path.length)
		if unit:within(endX, endY, reach) then
			self.reached(unit)
			return
		end
	end

	local aheadX, aheadY = path:point(along + config.lookAhead, run)
	local ahead, type = self.ahead, unit.type
	if not type.omniMovement or not isPlain(getmetatable(unit)) then
		self:moveTo(ahead:set(aheadX, aheadY), 0)
		self:faceMovement()
		return
	end

	-- AIController's moveTo(ahead, 0) and faceMovement() for such a unit, in place: hundreds walk here, and each does so in every tick
	local speed = if type.canBoost then unit:speed() else f32(f32(type.speed) * unit:floorSpeedMultiplier())
	local dx, dy = f32(aheadX - x), f32(aheadY - y)
	local len2, speed2 = f32(f32(dx * dx) + f32(dy * dy)), f32(speed * speed)
	if len2 ~= 0 and len2 ~= speed2 then
		local scale = f32(math.sqrt(f32(speed2 / len2)))
		dx, dy = f32(dx * scale), f32(dy * scale)
	end
	-- neither NaN nor infinite, nor nothing
	if dx - dx == 0 and dy - dy == 0 and (dx ~= 0 or dy ~= 0) then
		ahead.x, ahead.y = dx, dy
		unit:moveAt(ahead)
	end

	local vel = unit.vel
	local velX, velY = vel.x, vel.y
	if not (f32(f32(velX * velX) + f32(velY * velY)) < MOVING) then
		local angle = f32(Mathf.atan2(velX, velY) * Mathf.radiansToDegrees)
		if angle < 0 then
			angle = f32(angle + 360)
		end
		unit.rotation =
			Angles.moveToward(unit.rotation, angle, f32(f32(type.rotateSpeed * Time.delta) * unit.speedMultiplier))
	end
end

return PathAI
