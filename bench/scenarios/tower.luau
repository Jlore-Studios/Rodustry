--!strict
-- Rodustry: original file (GPL-3.0).
-- A full wave of Tower Defense (src/core/modes/TowerDefense): wave 40 on the first map, against turrets all along the
-- path, with four players.
local Api = require("../../src/api")
local base = require("../base")
local Canvas = require("../Canvas")
local EventType = require("../../src/core/game/EventType")
local Events = require("../../src/core/arc/Events")
local Host = require("../../src/api/Host")
local players = require("../players")
local Rand = require("../../src/core/arc/math/Rand")
local TowerConfig = require("../../src/core/modes/TowerConfig")
local TowerDefense = require("../../src/core/modes/TowerDefense")
local Vars: any = require("../../src/core/Vars")

local PLAYERS = 4
-- As upstream counts, from 0: a wave in which most of the config's groups come, 44 enemies.
local WAVE = 39
local TURRETS = { "duo", "hail", "lancer", "salvo", "ripple", "cyclone", "arc", "wave" }

local canvas: Canvas.Canvas
local bots: { players.Bot } = {}
local mode: TowerDefense.TowerDefense
local deaf: () -> ()

return table.freeze({
	about = "Tower Defense, the fortieth wave, 44 enemies, 4 players",
	seed = 4004,
	warm = 60,
	ticks = 420,

	start = function(seed: number): Api.World
		local world = Api.createWorld({
			map = { width = 10, height = 10, blocks = { { block = "core-shard", x = 5, y = 5 } } },
			seed = seed,
		})
		local logic = (Host.current() :: Host.Host).logic
		-- The path as it was when the baseline was written.
		mode = TowerDefense.new(logic, TowerConfig.with({ coreSides = false }))
		mode:start(1)
		local map = mode:map()
		local rand = Rand.new(seed)
		local team = Vars.state.rules.defaultTeam

		-- What the ground leaves free: neither the path nor rock.
		canvas = Canvas.new(map.width, map.height)
		for _, tile in Vars.world.tiles do
			if tile:block().name ~= "air" or mode.path:covers(tile.x, tile.y, mode.config.pathReach) then
				canvas:take(tile.x, tile.y)
			end
		end
		-- Turrets in rows, thinner away from the path, with power and menders between them.
		for y = 2, map.height - 4, 4 do
			for x = 2, map.width - 4, 4 do
				if mode.path:covers(x + 1, y + 1, 8) then
					base.turret(canvas, team.name, TURRETS[rand:randomInt(#TURRETS - 1) + 1], x, y)
					canvas:put(team.name, "mender", x + 3, y)
				end
			end
		end
		for y = 6, map.height - 4, 12 do
			for x = 5, map.width - 4, 12 do
				canvas:put(team.name, "power-node", x, y, 0, base.link)
				canvas:put(team.name, "battery", x, y - 1, 0, base.charge)
				canvas:put(team.name, "solar-panel-large", x + 1, y + 1)
			end
		end
		for y = 1, map.height - 3, 2 do
			for x = 1, map.width - 3, 2 do
				if mode.path:covers(x, y, 4) then
					canvas:put(team.name, "titanium-wall-large", x, y)
				end
			end
		end
		for _, placed in canvas.blocks do
			Vars.world:tile(placed.x, placed.y):setNet(Vars.content:block(placed.block), team, placed.rotation)
		end
		canvas:finish()
		deaf = Events.collect(function()
			Events.on(EventType.PlayerJoin, function(e: any)
				mode:join(e.player)
			end)
		end)
		table.clear(bots)
		for i = 1, PLAYERS do
			local id = `player {i}`
			players.join(world, id, team.name)
			local corner = map.path[i + 1]
			table.insert(bots, {
				id = id,
				x = corner[1] * Vars.tilesize,
				y = corner[2] * Vars.tilesize,
				shoots = true,
			})
		end

		Vars.state.wave = WAVE
		logic:runWave()
		return world
	end,

	stop = function(world: Api.World)
		deaf()
		mode:stop()
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	act = function(world: Api.World, tick: number)
		players.act(world, bots, tick)
		if tick % 120 == 0 then
			base.reload(canvas)
		end
	end,
})
