--!strict
-- Rodustry: original file (GPL-3.0).
-- The static fog where a host spreads work over frames (Spread): what the player's team has seen, and many things seen at once, come into it
-- by and by. It ends as what upstream draws at once, pixel by pixel, and what is on the screen is there first.
local assert = require("../../assert")
local Bits = require("../../../src/core/arc/struct/Bits")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local FogControl: any = require("../../../src/core/game/FogControl")
local FogRenderer: any = require("../../../src/core/graphics/FogRenderer")
local GameState: any = require("../../../src/core/core/GameState")
local Rand = require("../../../src/core/arc/math/Rand")
local Spread = require("../../../src/core/graphics/Spread")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local painted: any = require("../../../tools/mirror/painted")

local WIDTH, HEIGHT = 100, 80
-- What the camera sees, in tiles.
local LEFT, BOTTOM, RIGHT, TOP = 30, 30, 59, 49

type Scene = {
	frame: (steps: number) -> (),
	-- How many pixels differ, in the view and outside of it.
	differ: () -> (number, number),
	-- Whether the one that spreads has light where the other has none.
	ahead: () -> boolean,
	see: (x: number, y: number, radius: number, team: any?) -> (),
	pending: () -> boolean,
	seen: { [any]: any },
}

local function scene(run: (it: Scene) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.state = GameState.new()
	local later: any, whole: any
	local _, registered = listeners.capture(function()
		Vars.world = World.new()
		later, whole = FogRenderer.new(), FogRenderer.new()
	end)
	Vars.world:resize(WIDTH, HEIGHT):fill()
	local list = drawn.setupRenderer()
	local rules = Vars.state.rules
	rules.fog, rules.staticFog = true, true
	Vars.indexer = {
		getFlagged = function(): any
			return {}
		end,
	}
	local rand = Rand.new(5)
	local seen: { [any]: any } = {}
	for _, team in { Team.sharded, Team.crux } do
		local bits = Bits.new(WIDTH * HEIGHT)
		for _ = 1, 400 do
			local from = rand:randomInt(0, WIDTH * HEIGHT - 1)
			bits:set(from, math.min(from + rand:randomInt(1, 9), WIDTH * HEIGHT))
		end
		seen[team] = bits
	end
	Vars.fogControl = {
		getDiscovered = function(_self: any, team: any): any
			return seen[team]
		end,
	}
	Vars.player = { team = Team.sharded }
	Core.camera:resize((RIGHT - LEFT + 1) * 8, (TOP - BOTTOM + 1) * 8)
	Core.camera.position:set((LEFT + RIGHT + 1) * 4, (BOTTOM + TOP + 1) * 4)
	Core.camera:update()
	local steps = 0
	local paint = painted.new()
	local function light(of: any, x: number, y: number): number
		return bit32.band(buffer.readu32(paint.known[of.staticFog].pixels, (y * WIDTH + x) * 4), 255)
	end
	local ok, err = xpcall(
		run,
		debug.traceback,
		{
			seen = seen,
			frame = function(count: number)
				steps = count
				list:begin()
				Draw.reset()
				Draw.z(0)
				Spread.run = function(step: () -> boolean): boolean
					for _ = 1, steps do
						if not step() then
							return false
						end
					end
					return true
				end
				later:drawFog()
				Spread.run = nil
				whole:drawFog()
				list:finish()
				paint:read(list)
			end,
			differ = function(): (number, number)
				local here, away = 0, 0
				for y = 0, HEIGHT - 1 do
					for x = 0, WIDTH - 1 do
						if light(later, x, y) ~= light(whole, x, y) then
							if x >= LEFT and x <= RIGHT and y >= BOTTOM and y <= TOP then
								here += 1
							else
								away += 1
							end
						end
					end
				end
				return here, away
			end,
			ahead = function(): boolean
				for y = 0, HEIGHT - 1 do
					for x = 0, WIDTH - 1 do
						if light(later, x, y) > light(whole, x, y) then
							return true
						end
					end
				end
				return false
			end,
			see = function(x: number, y: number, radius: number, team: any?)
				local hi, lo = FogControl.FogEvent.get(x, y, radius, (team or Vars.player.team).id)
				-- FogControl's own map has it a moment later.
				later:handleEvent(hi, lo)
				whole:handleEvent(hi, lo)
				FogControl.circle(seen[team or Vars.player.team], x, y, radius)
			end,
			pending = function(): boolean
				return later.copied ~= nil or later.far.size > 0 or later.events.size > 0
			end,
		} :: any
	)
	Spread.run = nil
	listeners.remove(registered)
	drawn.teardownRenderer()
	assert.equal(ok, true, tostring(err))
end

local function finish(it: Scene, where: string)
	local frames = 0
	while it.pending() do
		it.frame(3)
		assert.equal(it.ahead(), false, where)
		frames += 1
		assert.truthy(frames < 200, `{where} never ends`)
	end
	local here, away = it.differ()
	assert.equal({ here, away }, { 0, 0 }, where)
	assert.truthy(frames > 2, `{where}: only {frames} frames`)
end

return keep({ Core, Vars }, {
	["what the team has seen is on the screen at once, and everywhere in the end"] = function()
		scene(function(it)
			it.frame(1)
			local here, away = it.differ()
			assert.equal(here, 0)
			assert.truthy(away > 100, `{away} pixels elsewhere wait`)
			finish(it, "the first team")
			Vars.player.team = Team.crux
			it.frame(1)
			assert.equal((it.differ()), 0)
			-- What it sees meanwhile, and another change before the last is done.
			it.see(10, 10, 6)
			it.see(80, 70, 8)
			it.frame(2)
			Vars.player.team = Team.sharded
			it.see(45, 40, 3)
			it.see(20, 60, 5, Team.crux)
			it.frame(1)
			finish(it, "the last team")
		end)
	end,

	["of many things seen at once those on the screen come first"] = function()
		scene(function(it)
			it.frame(1)
			finish(it, "at first")
			for i = 1, 30 do
				-- Every third one in the view.
				if i % 3 == 0 then
					it.see(LEFT + i // 2, BOTTOM + i // 2, 3)
				else
					it.see(5 + i * 3 % 20, 3 + i * 2, 4)
				end
			end
			local frames = 0
			repeat
				it.frame(3)
				frames += 1
				local here, away = it.differ()
				assert.truthy(here == 0 or away > 0, "what is seen is last")
			until here == 0
			assert.truthy(frames <= 4, `{frames} frames for what is seen`)
			local _, away = it.differ()
			assert.truthy(away > 0, "nothing waits")
			finish(it, "the rest")
		end)
	end,
})
