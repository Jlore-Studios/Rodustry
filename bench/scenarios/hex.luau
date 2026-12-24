--!strict
-- Rodustry: original file (GPL-3.0).
-- A round of Hex PvP (src/core/modes/HexPvp) with 16 players on 16 teams: each has a base in their hex and an army of 14
-- on its way to the next player's core, and flies about, shooting and building. start's second argument is another number of players.
local Api = require("../../src/api")
local base = require("../base")
local Canvas = require("../Canvas")
local EventType = require("../../src/core/game/EventType")
local Events = require("../../src/core/arc/Events")
local Groups: any = require("../../src/core/gen/Groups")
local HexConfig = require("../../src/core/modes/HexConfig")
local HexPvp = require("../../src/core/modes/HexPvp")
local Host = require("../../src/api/Host")
local players = require("../players")
local Rand = require("../../src/core/arc/math/Rand")
local Vars: any = require("../../src/core/Vars")

local PLAYERS = 16
-- From a core to its base's wall: what fits in a hex, whose nearest wall is 20 tiles away.
local FAR = 16
local TURRETS = { "duo", "hail", "lancer", "arc", "salvo" }
local ARMY = {
	{ unit = "dagger", count = 6 },
	{ unit = "mace", count = 2 },
	{ unit = "flare", count = 4 },
	{ unit = "horizon", count = 2 },
}

local canvas: Canvas.Canvas
local bots: { players.Bot } = {}
local mode: HexPvp.HexPvp
local deaf: () -> ()

-- The ground of a hex stays as the round made it, but a base clears the rock it stands on, as its player would.
local function build(team: string, x: number, y: number, rand: Rand.Rand)
	base.ring(canvas, team, x, y, FAR, TURRETS, rand)
	for rotation = 0, 3 do
		base.mine(canvas, team, x, y, rotation, 2, 8)
	end
	base.power(canvas, team, x + 3, y + 3, 9)
	base.belts(canvas, team, x - 11, y + 3, 9, 4)
	base.smelters(canvas, team, x - 13, y - 10, 2, false)
	canvas:put(team, "ground-factory", x + 3, y - 6, 1, function(it: any)
		base.stock({ silicon = 40, lead = 40 })(it)
		base.make("dagger")(it)
	end)
	canvas:put(team, "power-node-large", x + 7, y - 5, 0, base.link)
	canvas:put(team, "mend-projector", x + 7, y - 8)
end

return table.freeze({
	about = "Hex PvP, 37 hexes, 16 players with a base and 14 units each",
	seed = 1601,
	warm = 60,
	ticks = 240,

	start = function(seed: number, among: number?): Api.World
		local count = among or PLAYERS
		-- The mode makes its own map. A world comes with one.
		local world = Api.createWorld({
			map = { width = 10, height = 10, blocks = { { block = "core-shard", x = 5, y = 5 } } },
			mode = "pvp",
			rules = { pvpAutoPause = false },
			seed = seed,
		})
		-- Without the time that a newcomer is safe, so that there is war everywhere at once.
		mode = HexPvp.new((Host.current() :: Host.Host).logic, HexConfig.with({ newcomerTicks = 0 }))
		mode:start(seed)
		-- The mode gives a player who comes a hex and a team.
		deaf = Events.collect(function()
			Events.on(EventType.PlayerJoin, function(e: any)
				mode:join(e.player)
			end)
		end)
		for i = 1, count do
			players.join(world, `player {i}`, "derelict")
		end

		local grid = mode.grid
		local rand = Rand.new(seed)
		canvas = Canvas.new(grid.size, grid.size)
		local homes: { { x: number, y: number, team: any } } = {}
		for _, player in Groups.player do
			for hex = 0, grid.count - 1 do
				if mode:owner(hex) == player.team then
					local x, y = grid:middle(hex)
					table.insert(homes, { x = x, y = y, team = player.team })
				end
			end
		end
		assert(#homes == count, "every player has a hex")
		for _, home in homes do
			for y = home.y - 1, home.y + 1 do
				for x = home.x - 1, home.x + 1 do
					canvas:take(x, y)
				end
			end
			build(home.team.name, home.x, home.y, rand)
		end
		for _, placed in canvas.blocks do
			Vars.world
				:tile(placed.x, placed.y)
				:setNet(Vars.content:block(placed.block), base.teamOf(placed.team), placed.rotation)
		end
		canvas:finish()

		table.clear(bots)
		for i, home in homes do
			local target = homes[i % count + 1]
			for _, group in ARMY do
				local kind = Vars.content:unit(group.unit)
				for _ = 1, group.count do
					local x = (home.x + rand:randomInt(6) - 3) * Vars.tilesize
					local y = (home.y + rand:randomInt(6) - 3) * Vars.tilesize
					base.send(kind:spawn(home.team, x, y), target.x * Vars.tilesize, target.y * Vars.tilesize)
				end
			end
			local plans = {}
			for k = 0, 9 do
				table.insert(plans, { block = "copper-wall", x = home.x - 9 + k * 2, y = home.y - 17 })
			end
			table.insert(bots, {
				id = `player {i}`,
				x = home.x * Vars.tilesize,
				y = home.y * Vars.tilesize,
				plans = plans,
				shoots = true,
			})
		end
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
