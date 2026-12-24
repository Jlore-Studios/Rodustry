--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds in which tools/paths looks at finding the way: the bench's, and the campaign's sectors, the largest base under attack above
-- all. `own` loads a module, of this checkout or another.
local fs = require("@lune/fs")
local landing = require("../bases/landing")

local scenes = {}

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
	if fs.isFile(`bench/scenarios/{name}.luau`) then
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
		landing.open(own("src/core/ui/dialogs/PlanetDialog"))
		local base = name == "base"
		local world = host.create({ campaign = { sector = landing.sector(if base then "serpulo-27" else name) } })
		local rules = Vars.state.rules
		rules.canGameOver = false
		if base then
			rules.waveTimer = false
			for i = 0, 99 do
				local team = if i < 40 then rules.defaultTeam else rules.waveTeam
				local x, y = 496 + i % 10 * 5, 40 + i // 10 * 3
				Vars.content:unit(KINDS[i % #KINDS + 1]):spawn(team, x * 8, y * 8)
			end
		else
			-- Its own waves, as far on as they are after an hour or so, one after another.
			rules.waves, rules.waveTimer, rules.waitEnemies = true, true, false
			rules.waveSpacing = 120
			Vars.state.wave, Vars.state.wavetime = 30, 60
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
