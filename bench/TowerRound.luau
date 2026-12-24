--!strict
-- Rodustry: original file (GPL-3.0).
-- A round of Tower Defense late in it, for bench/scenarios/tower20, tower40 and tower60: eight players with a client each, who are sent
-- everything, the turrets that such a team has by that wave, what feeds them, and the last three waves on the road at once. A wave comes
-- every 45 seconds and the slow ones need two minutes and more for the road, so each of those waves is as far along as its units walk, and
-- fewer of a wave are left the further it got: a defence that just holds.
local Api = require("../src/api")
local base = require("./base")
local Canvas = require("./Canvas")
local Groups: any = require("../src/core/gen/Groups")
local Host = require("../src/api/Host")
local players = require("./players")
local Rand = require("../src/core/arc/math/Rand")
local TowerDefense = require("../src/core/modes/TowerDefense")
local Time = require("../src/core/arc/util/Time")
local Vars: any = require("../src/core/Vars")

local TowerRound = {}

local PLAYERS = 8
-- The waves that are on the road.
local WAVES = 3
-- A turret's place with what stands beside it, in tiles.
local CELL = 4
-- How far from the road turrets are put, in tiles.
local NEAR = 9

export type Turrets = { { block: string, count: number } }

-- What the bench runs (bench/init's Scenario), for the wave that has just come and the turrets of the team.
function TowerRound.scenario(wave: number, turrets: Turrets): any
	local canvas: Canvas.Canvas
	local bots: { players.Bot } = {}
	local mode: TowerDefense.TowerDefense

	-- The places for turrets, those first that reach most of the road.
	local function places(width: number, height: number): { { x: number, y: number, score: number } }
		local points: { { number } } = {}
		for along = 0, mode.path.length, 16 do
			local x, y = mode.path:point(along)
			table.insert(points, { x / Vars.tilesize, y / Vars.tilesize })
		end
		local out = {}
		for y = 2, height - CELL, CELL do
			for x = 2, width - CELL, CELL do
				if not mode.path:covers(x + 1, y + 1, NEAR) or not canvas:free(x, y, 3) then
					continue
				end
				local score = 0
				for _, point in points do
					if (point[1] - x) ^ 2 + (point[2] - y) ^ 2 < 20 ^ 2 then
						score += 1
					end
				end
				table.insert(out, { x = x, y = y, score = score })
			end
		end
		table.sort(out, function(a, b)
			if a.score ~= b.score then
				return a.score > b.score
			end
			return if a.y ~= b.y then a.y < b.y else a.x < b.x
		end)
		return out
	end

	local function build(rand: Rand.Rand, team: string)
		local map = mode:map()
		local core = map.path[#map.path]
		canvas = Canvas.new(map.width, map.height)
		for _, tile in Vars.world.tiles do
			if tile:block().name ~= "air" or mode.path:covers(tile.x, tile.y, mode.config.pathReach) then
				canvas:take(tile.x, tile.y)
			end
		end
		-- What the team lives on: two rows of drills into the core, smelters, and belts on their way.
		base.mine(canvas, team, core[1], core[2], 2, 3, 20)
		base.mine(canvas, team, core[1], core[2], 1, 3, 9)
		base.smelters(canvas, team, 8, 14, 3, false)
		base.belts(canvas, team, 44, 14, 14, 6)
		base.power(canvas, team, 60, 16, 9)
		base.power(canvas, team, 20, 62, 6)

		local free = places(map.width, map.height)
		local kinds: { string } = {}
		for _, kind in turrets do
			for _ = 1, kind.count do
				table.insert(kinds, kind.block)
			end
		end
		assert(#free >= #kinds, `room for {#free} turrets of {#kinds}`)
		for i, place in free do
			if #kinds == 0 then
				break
			end
			local kind = table.remove(kinds, rand:randomInt(#kinds - 1) + 1) :: string
			base.turret(canvas, team, kind, place.x, place.y)
			if i % 3 == 0 then
				canvas:put(team, "power-node", place.x + 3, place.y, 0, base.link)
				canvas:put(team, "battery", place.x + 3, place.y + 1, 0, base.charge)
			else
				canvas:put(team, "mender", place.x + 3, place.y)
			end
			for along = 0, 3 do
				canvas:put(team, "conveyor", place.x + along, place.y + 3, 0, base.carry("graphite"))
			end
		end
		for _, placed in canvas.blocks do
			Vars.world
				:tile(placed.x, placed.y)
				:setNet(Vars.content:block(placed.block), Vars.state.rules.defaultTeam, placed.rotation)
		end
		canvas:finish()
		-- Each was built at a time of its own, so they don't all look for a target in the same tick.
		for _, building in Groups.build do
			local block = building.block
			if block.timerTarget ~= nil then
				building.timerField.times[block.timerTarget + 1] = Time.time - rand:randomInt(19)
			end
		end
	end

	-- The waves come, each is put where its units are by now, and what the turrets have got of it is taken out.
	local function march(rand: Rand.Rand, logic: any)
		local path = mode.path
		for back = WAVES - 1, 0, -1 do
			local from = #mode.enemies
			Vars.state.wave = wave - back
			logic:runWave()
			local age = back * mode.config.waveSpacing + 10 * 60
			for i = from + 1, #mode.enemies do
				local unit = mode.enemies[i].unit
				local along = age * unit.type.speed * (0.8 + rand:random(0.2))
				if rand:random(1) < along / path.length * 1.1 then
					unit:remove()
					continue
				end
				local x, y = path:point(along)
				unit:set(x + rand:random(16) - 8, y + rand:random(16) - 8)
				unit.controller.along = along
				unit.controller.mark = along
			end
		end
	end

	return table.freeze({
		about = `Tower Defense, wave {wave}, {PLAYERS} players with a client`,
		seed = 4000 + wave,
		warm = 60,
		ticks = 300,

		start = function(seed: number): Api.World
			-- The world keeps its mode to itself.
			local modes: any = TowerDefense
			local make = modes.new
			modes.new = function(...: any): any
				mode = make(...)
				return mode
			end
			local world = Api.createWorld({ mode = "towerDefense", seed = seed, round = "Switchback" })
			modes.new = make
			local rand = Rand.new(seed)
			local team = Vars.state.rules.defaultTeam
			build(rand, team.name)
			table.clear(bots)
			local corners = mode:map().path
			for i = 1, PLAYERS do
				local id = `player {i}`
				local ok, why = world:join({ id = id, name = id, client = true, deltas = true })
				assert(ok, why)
				world:packets(id)
				local at = corners[(i - 1) % (#corners - 1) + 2]
				table.insert(bots, { id = id, x = at[1] * Vars.tilesize, y = at[2] * Vars.tilesize, shoots = true })
			end
			world:step()
			for _, bot in bots do
				world:packets(bot.id)
				assert(world:apply(bot.id, { type = "connectConfirm" }))
			end
			march(rand, (Host.current() :: Host.Host).logic)
			return world
		end,

		stop = function(world: Api.World)
			world:close()
		end,

		standing = function(): number
			return canvas:standing()
		end,

		act = function(world: Api.World, tick: number)
			players.act(world, bots, tick)
			for _, bot in bots do
				world:packets(bot.id)
			end
			if tick % 120 == 0 then
				base.reload(canvas)
			end
		end,
	})
end

return table.freeze(TowerRound)
