--!strict
-- Rodustry: original file (GPL-3.0).
-- The players of a bench: they join through the API and send what a client sends, fifteen times a second. Each flies round
-- a point, shoots about and builds. All of it follows from the tick, so it is the same every time.
local Api = require("../src/api")
local Groups: any = require("../src/core/gen/Groups")
local Mathf = require("../src/core/arc/math/Mathf")

local players = {}

export type Bot = {
	id: string,
	-- Where it flies, in world units.
	x: number,
	y: number,
	-- What it asks for, a second each, over and over. A plan that is done stays done.
	plans: { { [string]: any } }?,
	shoots: boolean?,
}

-- Ticks between a client's snapshots: upstream's NetClient.playerSyncTime, 66 ms.
local EVERY = 4
-- How far round its point a bot flies, in world units, and how many ticks a round takes.
local RADIUS, ROUND = 60, 600
-- What a client sees at once, in world units.
local VIEW_WIDTH, VIEW_HEIGHT = 700, 400

function players.join(world: Api.World, id: string, team: string?)
	local ok, why = world:join({ id = id, name = id, team = team })
	assert(ok, why)
end

function players.act(world: Api.World, bots: { Bot }, tick: number)
	for i, bot in bots do
		if (tick + i) % EVERY ~= 0 then
			continue
		end
		local angle = (tick / ROUND * 360 + i * 77) % 360
		local x, y = bot.x + Mathf.cosDeg(angle) * RADIUS, bot.y + Mathf.sinDeg(angle) * RADIUS
		local plans = nil
		if bot.plans ~= nil then
			plans = { bot.plans[tick // 60 % #bot.plans + 1] }
		end
		world:apply(bot.id, {
			type = "clientSnapshot",
			x = x,
			y = y,
			pointerX = x + Mathf.cosDeg(angle * 3 % 360) * 100,
			pointerY = y + Mathf.sinDeg(angle * 3 % 360) * 100,
			shooting = bot.shoots == true,
			plans = plans,
			viewX = x,
			viewY = y,
			viewWidth = VIEW_WIDTH,
			viewHeight = VIEW_HEIGHT,
		})
	end
end

-- How many of the players have a unit.
function players.alive(): number
	local count = 0
	for _, player in Groups.player do
		if not player:dead() then
			count += 1
		end
	end
	return count
end

return players
