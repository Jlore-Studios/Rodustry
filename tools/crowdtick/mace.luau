--!nocheck
-- Rodustry: original file (GPL-3.0).
-- A scratch script of the lane crowdtick, as it was used: docs/lanes/crowdtick.md has what came of it.
local Api = require("../../src/api")
local Ranks = require("../../src/core/entities/Ranks")
local Team = require("../../src/core/game/Team")
local Vars = require("../../src/core/Vars")
for _, set in { {"mace"}, {"dagger","mace","nova"} , {"dagger","mace","nova","fortress","atrax","zenith"}} do for _, L in {1,2,3} do for _, c in {math.huge,1} do
	Ranks.crowd=c
	local world = Api.createWorld({map={width=200,height=60,blocks={{block="core-shard",x=5,y=30},{block="core-shard",x=194,y=30,team="crux"}}},mode="sandbox",seed=5}) Vars.state.rules.canGameOver=false
	local us, f = {}, {}
	for i,k in set do us[i]=Vars.content:unit(k):spawn(Team.crux,1500,40+i*60) end
	local text = `{#set} L{L} {c}: `
	world:step(60,L)
	for r=1,5 do
		for i,u in us do f[i]={u.x,u.y} end
		world:step(60,L)
		text ..= " | " for i,u in us do text ..= string.format("%.1f ", math.sqrt((u.x-f[i][1])^2+(u.y-f[i][2])^2)) end
	end
	print(text) world:close()
end end end
