--!nocheck
-- Rodustry: original file (GPL-3.0).
-- A scratch script of the lane crowdtick, as it was used: docs/lanes/crowdtick.md has what came of it.
local Api = require("../../src/api")
local CommandAI = require("../../src/core/ai/types/CommandAI")
local EntityIO = require("../../src/core/entities/EntityIO")
local Groups = require("../../src/core/gen/Groups")
local Team = require("../../src/core/game/Team")
local Time = require("../../src/core/arc/util/Time")
local Vars = require("../../src/core/Vars")
local Vec2 = require("../../src/core/arc/math/geom/Vec2")
local gameclient = require("../../tests/gameclient")
local host = require("../../tests/roblox/host")
local TICK = 1/60
local function rnd0(seed) local r = seed return function() r = (r*1103515245+12345)%2147483648 return r/2147483648 end end
local function timeline(kind, way, ms, seconds)
	local rnd = rnd0(5)
	local now, begun, out = 0, 0, {}
	local n = 0
	local function cost() n += 1 return ms/1000*(0.85+0.3*rnd()) + (if n%6==0 then .004 else 0) + (if rnd()<.05 then .018 else 0) end
	local function tick(t) local at = now; now += cost(); table.insert(out, {at=at, done=now, ticks=t}) end
	local beat
	if kind == "new" then
		local w = host.new(); 
		w.services.RunService = {Heartbeat={Connect=function(_,fn) beat=fn return {Disconnect=function() end} end}}
		w.load("roblox/server/Runner").new(function(t) tick(t) end, nil, function() return now end):start()
	else
		local pending = 0
		beat = function(s)
			pending += s*60 local due = math.floor(pending+1e-9) pending -= due due = math.min(due,4)
			local len = if s*60>=1.25 then due else 1
			if due>0 then for _=1,due,math.max(len,1) do tick(len) end end
		end
	end
	while now < seconds do
		local e = now + .0004
		now = if way=="late" then math.max(begun+TICK, e) else math.max((begun//TICK+1)*TICK+1e-7, e)
		local p = now-begun begun = now beat(p)
	end
	return out
end
local function play(line)
	local world = Api.createWorld({ map={width=300,height=60,blocks={{block="core-shard",x=290,y=30},{block="core-shard",x=10,y=30,team="crux"}}}, mode="sandbox", seed=4 })
	Vars.state.rules.canGameOver = false
	world:join({id="a",name="a",client=true,deltas=true})
	local arrivals = {{at=0, sent=world:packets("a")}}
	world:apply("a",{type="connectConfirm"})
	for i=1,12 do local u = Vars.content:unit(if i%2==0 then "flare" else "dagger"):spawn(Team.sharded, 60+i*20, 60+i*24) u:command():commandPosition(Vec2.new(2300, 60+i*24)) end
	for _, b in line do world:step(b.ticks,b.ticks) table.insert(arrivals,{at=b.done, sent=world:packets("a")}) end
	world:close()
	local moments, shown, reader, k = {}, {}, nil, 1
	local till = line[#line].done
	local base
	for f = 0, math.floor(till*60) do
		local t = f/60
		local sent = {}
		while k <= #arrivals and arrivals[k].at <= t do for _,p in arrivals[k].sent do table.insert(sent,p) end k+=1 end
		table.insert(moments,{sent=sent, look=function()
			base = base or Time.globalTime
			Time.globalTime = base + f
			for _,u in Groups.unit do u:interpolate() local l = shown[u.id] or {type=u.type.name} shown[u.id]=l table.insert(l,{t=t,x=u.x}) end
		end})
	end
	gameclient.play(moments,function() end,function(data)
		reader = reader or Api.packetReader() local p = reader:read(data)
		EntityIO.leastSpacing=200 EntityIO.spacing = if p~=nil then p.spacing else nil
		return p or {call="",handled=function() end}
	end)
	local sums = {}
	for _, l in shown do
		local s = sums[l.type] or {n=0,sq=0,v=0,jump=0} sums[l.type]=s
		local d = {}
		for i=2,#l do if l[i].t>4 and l[i].t<11 then table.insert(d,l[i].x-l[i-1].x) end end
		if #d>10 then local m=0 for _,v in d do m+=v end m/=#d
			for _,v in d do s.sq+=(v/m-1)^2 s.n+=1 if math.abs(v/m-1)>.25 then s.jump+=1 end end end
	end
	local text = ""
	for name,s in sums do if s.n > 0 then text ..= `  {name}: frame speed off {string.format("%.1f%%, over a quarter off in %.1f%%", math.sqrt(s.sq/s.n)*100, s.jump/s.n*100)}` end end
	return text
end
for _, ms in {20, 26} do for _, way in {"late","clock"} do for _, kind in {"old","new"} do
	local line = timeline(kind,way,ms,12)
	local a,b=0,0 for _,x in line do if x.at>4 then a+=1 b+=x.done-x.at end end
	print(ms, way, kind, string.format("%.1f updates/s, busy %.0f%%", a/8, b/8*100), play(line))
end end end
print("fast", play(timeline("old","clock",5,12)))
