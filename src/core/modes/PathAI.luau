--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- What drives a Tower Defense enemy: it walks the path to its end and pays no attention to anything else. It neither
-- targets nor shoots. What it does on reaching the core is the mode's to say.
local AIController = require("../entities/units/AIController")
local Time = require("../arc/util/Time")
local TowerConfig = require("./TowerConfig")
local TowerPath = require("./TowerPath")
local Vec2 = require("../arc/math/geom/Vec2")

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
	return self
end

function PathAI.instanceOf(x: any): boolean
	return AIController.isA(x, PathAI)
end

function PathAI.updateTargeting(_self: any) end

function PathAI.updateMovement(self: any)
	local unit, path, config = self.unit, self.path, self.config

	-- Only the stretch just ahead counts, or a push across to the path's next pass would be a short cut.
	local along = path:nearest(unit.x, unit.y, self.along, self.along + config.lookAhead)
	self.along = math.max(self.along, along)
	if self.along - self.mark >= config.stuckDistance then
		self.mark = self.along
		self.stuck = 0
	else
		self.stuck += Time.delta
		if self.stuck >= config.stuckTicks then
			self.stuck = 0
			unit:set(path:point(self.along))
		end
	end

	local endX, endY = path:point(path.length)
	local reach = self.margin + unit.hitSize / 2
	if self.along + reach >= path.length and unit:within(endX, endY, reach) then
		self.reached(unit)
		return
	end

	self.ahead:set(path:point(self.along + config.lookAhead))
	self:moveTo(self.ahead, 0)
	self:faceMovement()
end

return PathAI
