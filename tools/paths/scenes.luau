--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds in which tools/paths looks at finding the way: the bench's, the largest base under attack, and the game's own maps
-- with their waves. `own` loads a module, of this checkout or another.
local landing = require("../bases/landing")

local scenes = {}

local BENCH =
	{ hex = true, tower = true, serpulo = true, fight = true, crowd = true, hex5 = true, hex15 = true, hex30 = true }
local KINDS = { "dagger", "nova", "mace", "flare", "horizon", "fortress", "zenith", "atrax" }

-- One building falls every `every` ticks: one that is solid, as a wall or a turret, by chance.
local function falling(own: (string) -> any, every: number): (tick: number) -> ()
	local Groups, Rand = own("src/core/gen/Groups"), own("src/core/arc/math/Rand")
	local rand = Rand.new(77)
	return function(tick: number)
		if tick % every ~= 0 then
			return
		end
		for _ = 1, 40 do
			local count = Groups.build:size()
			local build = if count == 0 then nil else Groups.build:index(rand:randomInt(count - 1))
			if build ~= nil and not build.dead and build.block.solid and build.block.name:find("^core") == nil then
				build:kill()
				return
			end
		end
	end
end

function scenes.play(own: (string) -> any, name: string, body: (step: (tick: number) -> (), hash: () -> string) -> ())
	if BENCH[name] then
		local scenario = own(`bench/scenarios/{name}`)
		local world = scenario.start(scenario.seed)
		body(function(tick: number)
			scenario.act(world, tick)
			world:step()
		end, function(): string
			return world:hash()
		end)
		scenario.stop(world)
		return
	end

	local host = own("tests/hostcampaign")
	host.closing(function()
		local Vars = own("src/core/Vars")
		local world
		if name == "base" then
			landing.open(own("src/core/ui/dialogs/PlanetDialog"))
			world = host.create({ campaign = { sector = landing.sector("serpulo-27") } })
			local rules = Vars.state.rules
			rules.waveTimer, rules.canGameOver = false, false
			for i = 0, 99 do
				local team = if i < 40 then rules.defaultTeam else rules.waveTeam
				local x, y = 496 + i % 10 * 5, 40 + i // 10 * 3
				Vars.content:unit(KINDS[i % #KINDS + 1]):spawn(team, x * 8, y * 8)
			end
		else
			error(`no scene {name}`, 0)
		end
		local fall = falling(own, 20)
		body(function(tick: number)
			fall(tick)
			world:step()
		end, function(): string
			return world:hash()
		end)
	end)()
end

return table.freeze(scenes)
