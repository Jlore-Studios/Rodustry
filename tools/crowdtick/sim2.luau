--!nocheck
-- Rodustry: original file (GPL-3.0).
-- A scratch script of the lane crowdtick, as it was used: docs/lanes/crowdtick.md has what came of it.
-- models of the scheduler; costs in ms per beat; policies
local T = 1000/60
local seedv = 1
local function rnd() seedv = (seedv * 1103515245 + 12345) % 2147483648 return seedv/2147483648 end
local function run(model, policy, costOf, secs)
	seedv = 7
	local now, ran, last = 0, {}, 0
	local start = 0
	local prevStart, grid = 0, 0
	while now < secs*1000 do
		local seconds = start - prevStart
		prevStart = start
		local steps = policy(seconds)
		local t = start
		for _, n in steps do
			table.insert(ran, {t=t, n=n})
			t += costOf(n)
		end
		t += 0.5
		if model == "end" then
			start = math.max(prevStart + T, t)
		elseif model == "grid" then
			grid = math.max(grid, prevStart)
			local k = math.ceil((t)/T - 1e-9)
			start = math.max(k*T, prevStart + T*0.5)
			if t > k*T then start = t end
			-- late frame starts at once if it overran its slot
			local nextslot = (math.floor(prevStart/T+1e-6)+1)*T
			start = math.max(nextslot, t)
		end
		start += rnd()*0.6
		now = start
	end
	return ran
end
local function report(name, ran)
	local sp, world, dev = {}, 0, {}
	local snaps, since, lastSnap = {}, 0, nil
	local t0
	for i, b in ran do
		if b.t > 3000 then
			t0 = t0 or b.t
			if i > 1 then table.insert(sp, b.t - ran[i-1].t) end
			since += b.n
			if since >= 12 then
				if lastSnap then table.insert(snaps, (b.t - lastSnap) - since*T) end
				lastSnap = b.t; since = 0
			end
			world += b.n
		end
	end
	local function st(l) table.sort(l) local s=0 for _,v in l do s+=v end local m=s/#l local q=0 for _,v in l do q+=(v-m)^2 end return m, math.sqrt(q/#l), l[1], l[math.ceil(#l*.99)] end
	local m,sd,lo,hi = st(sp)
	local sm,ssd = st(snaps)
	print(string.format("%-26s beats/s %.1f  spacing sd %.1f  %.1f..%.1f(99)  ticks/s %.1f  snapshot off sd %.1f mean %.1f", name, 1000/m, sd, lo, hi, world/((ran[#ran].t-t0)/1000), ssd, sm))
end
local function now_()
	local pending = 0
	return function(ms)
		pending += ms/T
		local due = math.floor(pending+1e-9); pending -= due
		due = math.min(due,4)
		local len = if ms/T >= 1.25 then due else 1
		local out = {}
		if due>0 then for _=1,due,math.max(len,1) do table.insert(out,len) end end
		return out
	end
end
local function slack(n, s, drift)
	local pending = 0
	return function(ms)
		pending += ms/T
		if pending < n - s then return {} end
		local due = n
		if pending >= n + drift then due = math.min(4, math.floor(pending+1e-9)) end
		pending -= due
		if pending >= 1 then pending = 1-0 end
		return {due}
	end
end

local function apart(n, least, s)
	local pending, since = 0, 0
	return function(ms)
		pending += ms/T; since += ms/T
		if since < least or pending < n - s then return {} end
		local due = math.clamp(math.floor(pending+0.25), n, 4)
		pending -= due; since = 0
		if pending > 1 then pending = 1 end
		return {due}
	end
end
for _, spike in {0, 1} do
for _, c in {18, 20, 24, 29, 32, 38} do
	local k = 0
	local costOf = function(n) k += 1
		return c*(0.85+0.3*rnd()) + (if k%6==0 then 5 else 0) + (n-1)*0.7 + (if spike==1 and rnd()<0.06 then 20 else 0) end
	print("cost", c, "spike", spike)
	for _, model in {"end","grid"} do
		report(model.." now", run(model, now_(), costOf, 40))
		local n = if c < 30 then 2 else 3
		report(`{model} slack.25`, run(model, slack(n,.25,1), costOf, 40))
		for _, l in {0.5, 0.35} do for _, s in {0.25,0.5} do
			report(`{model} apart n-{l} s{s}`, run(model, apart(n,n-l,s), costOf, 40))
		end end
	end
end end
