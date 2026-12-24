--!strict
-- Rodustry: original file (GPL-3.0).
-- The fight of tools/bases/fight.txt on a server, for tools/bases/battle and pair: units of both sides at tile 520, 54, the most
-- crowded place of serpulo-27. None dies and nothing breaks, unless `mortal`, so that its seconds stay alike.
local KINDS = { "dagger", "nova", "mace", "flare", "horizon", "fortress", "zenith", "atrax" }

return function(load: (path: string) -> any, units: number, mortal: boolean?)
	local Vars = load("src/core/Vars")
	local rules = Vars.state.rules
	rules.waveTimer, rules.canGameOver = false, false
	if not mortal then
		for _, team in { rules.defaultTeam, rules.waveTeam } do
			rules.teams:get(team).unitHealthMultiplier = 10000
			rules.teams:get(team).blockHealthMultiplier = 10000
		end
	end
	for i = 0, units - 1 do
		local team = if i < units * 0.4 then rules.defaultTeam else rules.waveTeam
		local x, y = 496 + i % 10 * 5, 40 + i // 10 * 3
		Vars.content:unit(KINDS[i % #KINDS + 1]):spawn(team, x * 8, y * 8)
	end
end
