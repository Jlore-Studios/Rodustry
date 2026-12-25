--!strict
-- Rodustry: original file (GPL-3.0).
-- What a late client's bullets do to whom they hit: next to nothing. In a server's game it is the server that says what health a unit has, whom a
-- fire or a frost holds and who is dead, some five times a second. A client works all of it out as well, for the moment until then, and in a large
-- fight that is an eighth of what its game takes. So one that is late (roblox/client/Slow) does without while it is: who is hit flashes, and the
-- bullet ends, goes on or bursts where it did, but who stands in a beam or a burst isn't looked for, and has the health that the server gave.
--
-- As ever: whatever may hit the player's own unit, what heals, all of a server and of a world of one's own.
local BulletType = require("../core/entities/bullet/BulletType") :: any
local Damage = require("../core/entities/Damage") :: any
local Vars = require("../core/Vars") :: any

local Hits = {}

-- Whether the client is late. The host sets it.
Hits.late = false

local function spares(): boolean
	return Hits.late and Vars.net:client()
end

-- Whether the player's own unit is another team's than this and within so much of a place.
local function own(team: any, x: number, y: number, reach: number): boolean
	local player = Vars.player
	if player == nil or player:dead() then
		return false
	end
	local unit = player.unit
	if unit.team == team then
		return false
	end
	local dx, dy, far = unit.x - x, unit.y - y, reach + unit.hitSize + 8
	return dx * dx + dy * dy <= far * far
end

-- Damage.collideLine. How long a beam is drawn is worked out in it.
local function line(whole: any): any
	return function(
		hitter: any,
		team: any,
		x: number,
		y: number,
		angle: number,
		length: number,
		large: boolean?,
		laser: boolean?,
		pierce: number?
	)
		if not spares() or hitter.type:heals() or own(team, x, y, length) then
			whole(hitter, team, x, y, angle, length, large, laser, pierce)
			return
		end
		hitter.fdata = Damage.findLength(hitter, length, laser ~= false, if pierce == nil then -1 else pierce)
	end
end

-- Damage.damage and Damage.status of a team's bullet, whose forms all begin so. The others, as an explosion's, are nobody's.
local function around(whole: any): any
	return function(team: any, x: any, y: any, radius: any, ...: any)
		if type(team) == "table" and spares() and not own(team, x, y, radius) then
			return
		end
		whole(team, x, y, radius, ...)
	end
end

-- BulletType.hitEntity.
local function entity(whole: any): any
	return function(self: any, bullet: any, hit: any, health: number)
		if
			not spares()
			or hit.components == nil
			or not hit.components.UnitComp
			or hit:isLocal()
			or self.maxDamageFraction > 0
		then
			whole(self, bullet, hit, health)
			return
		end
		hit.hitTime = 1
		self:handlePierce(bullet, health + math.max(hit.shield, 0), hit.x, hit.y)
	end
end

-- Puts them in place, once.
function Hits.install()
	if Hits.installed then
		return
	end
	Hits.installed = true
	Damage.collideLine = line(Damage.collideLine)
	Damage.damage, Damage.status = around(Damage.damage), around(Damage.status)
	BulletType.hitEntity = entity(BulletType.hitEntity)
end
Hits.installed = false

return Hits
