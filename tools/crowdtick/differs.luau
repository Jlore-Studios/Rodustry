--!nocheck
-- Rodustry: original file (GPL-3.0).
-- A scratch script of the lane crowdtick, as it was used: docs/lanes/crowdtick.md has what came of it.
local process = require("@lune/process")
local Api = require("../../src/api")
local Groups = require("../../src/core/gen/Groups")
local Ranks = require("../../src/core/entities/Ranks")
local Team = require("../../src/core/game/Team")
local Vars = require("../../src/core/Vars")
local KINDS = {"dagger","nova","flare","dagger","dagger","mace","atrax","zenith","horizon","fortress"}
local function open(seed, w) local world = Api.createWorld({map={width=w or 90,height=60,blocks={{block="core-shard",x=5,y=30},{block="core-shard",x=(w or 90)-6,y=30,team="crux"}}},mode="sandbox",seed=seed}) Vars.state.rules.canGameOver=false return world end
local function way(crowd, length)
	local out = {}
	Ranks.crowd = crowd
	local world = open(3, 200)
	for i,k in {"dagger","mace","fortress","nova","atrax","zenith"} do local u = Vars.content:unit(k):spawn(Team.crux, 1500, 40+i*60) out[i]={u=u,k=k} end
	world:step(120,length)
	for _,o in out do o.x,o.y=o.u.x,o.u.y end
	world:step(600,length)
	for _,o in out do o.d=math.sqrt((o.u.x-o.x)^2+(o.u.y-o.y)^2) end
	world:close() return out
end
for _, length in {1,2} do
local a,b=way(math.huge,length),way(1,length)
for i,o in a do print(length, o.k, string.format("%.1f %.1f  %.3f", o.d, b[i].d, b[i].d/o.d)) end end
local function fight(crowd, seed)
	Ranks.crowd = crowd
	local world = open(seed)
	for i=1,120 do for _,t in {Team.sharded,Team.crux} do
		local side = if t==Team.sharded then 1 else -1
		local u = Vars.content:unit(KINDS[(i+seed)%10+1]):spawn(t, 360 - side*(70+(i%10)*14), 30+(i//10)*36+(seed*7)%13)
	end end
	local health, tick = nil, 0
	local all = Groups.unit:size()
	local half
	while tick < 1500 do world:step(1); tick += 1 if not half and Groups.unit:size() <= all/2 then half = tick end end
	local s,c = 0,0 for _,u in Groups.unit do if u.team==Team.sharded then s+=1 else c+=1 end end
	world:close() return half or 9999, s, c
end
local from, to = tonumber(process.args[1]), tonumber(process.args[2])
for seed = from, to do print("seed", seed, "java", fight(math.huge, seed)) print("seed", seed, "crowd", fight(1, seed)) end
