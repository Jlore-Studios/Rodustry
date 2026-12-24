--!nocheck
local side = require("./side")
local client = side("none", "", nil, function() end, function() end)
local load = client.load
local Core, Vars = load("src/core/arc/Core"), load("src/core/Vars")
Vars.content = Vars.content or load("src/core/core/ContentLoader").new()
Vars.content:createBaseContent()
local list = load("tests/drawn").setupRenderer()
Vars.renderer.drawLight, Vars.state.rules.lighting = false, false
Core.atlas = load("src/view/Sprites").atlas()
local Fx = load("src/core/content/Fx")
local Color = load("src/core/arc/graphics/Color")
local Time = load("src/core/arc/util/Time")
local function shot(fx, id, color, t, rot)
	list:begin()
	list:setSort(true)
	local life = fx:render(id, color, t, fx.lifetime, rot, 0, 0, nil)
	list:setSort(false)
	list:finish()
	local out = {}
	for i = 0, list.count - 1 do
		local k, tex = list:kind(i), list:source(i)
		local o =
			{ k = k, name = tex and tex.name, z = buffer.readf32(list.data, list.order[i + 1] * 92 + 4), p = {}, c = {} }
		if k == list.SPRITE then
			local x, y, w, h, r = list:rect(i)
			local c, s = math.cos(math.rad(r)), math.sin(math.rad(r))
			for _, q in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
				local a, b = q[1] * w / 2, q[2] * h / 2
				table.insert(o.p, { x + c * a - s * b, y + s * a + c * b })
			end
			o.c[1] = list:color(i)
		else
			for n = 0, 3 do
				local x, y, c = list:corner(i, n)
				table.insert(o.p, { x, y })
				o.c[n + 1] = c
			end
		end
		out[i + 1] = o
	end
	return out, life
end
local function same(a, b, turn, colors)
	if #a ~= #b then
		return false
	end
	local c, s = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	local worst = 0
	for i, o in a do
		local q = b[i]
		if o.k ~= q.k or o.name ~= q.name then
			return false
		end
		for n, p in o.p do
			local x, y = c * p[1] - s * p[2], s * p[1] + c * p[2]
			worst = math.max(worst, math.abs(x - q.p[n][1]), math.abs(y - q.p[n][2]))
			if o.name == "white" and o.k == 1 then
			end
		end
	end
	return worst < 0.02, worst
end
local names = {}
for n, fx in Fx do
	if type(fx) == "table" and fx.lifetime and fx.renderer then
		table.insert(names, n)
	end
end
table.sort(names)
print("name life layer clip mode tint cells/ages extents area(px at4)")
for _, n in names do
	local fx = Fx[n]
	local ok, err = pcall(function()
		local color = Color.valueOf("ffaa55")
		local mode, colors, zs, regs = "", {}, {}, {}
		local still, turned = true, true
		local area, reach, most, varied = 0, 0, 0, false
		local ages = math.min(16, math.ceil(fx.lifetime / 2))
		if fx.lifetime <= 16 then
			ages = math.ceil(fx.lifetime)
		end
		local tint, usescolor = true, false
		local lifeok = true
		for a = 0, ages - 1 do
			local t = (a + 0.5) / ages * fx.lifetime
			local s0, l = shot(fx, 7, color, t, 0)
			if math.abs(l - fx.lifetime) > 1e-3 then
				lifeok = false
			end
			still = still and same(s0, shot(fx, 7, color, t, 37), 0)
			turned = turned and same(s0, shot(fx, 7, color, t, 37), 37)
			local tt = Time.time
			Time.time += 33.3
			if not same(s0, shot(fx, 7, color, t, 0), 0) then
				varied = true
			end
			Time.time = tt
			local s1 = shot(fx, 7, Color.valueOf("3355ff"), t, 0)
			if not same(s0, s1, 0) then
				varied = true
			end
			local r = 0
			for i, o in s0 do
				zs[o.z] = true
				regs[o.name or "?"] = true
				for j, c in o.c do
					if c ~= s0[1].c[1] then
						tint = false
					end
					if c ~= s1[i].c[j] then
						usescolor = true
					end
				end
				for _, p in o.p do
					r = math.max(r, math.abs(p[1]), math.abs(p[2]))
				end
			end
			reach = math.max(reach, r)
			area += (2 * r * 4 + 4) ^ 2
			most = math.max(most, #s0)
		end
		local zc, rl = 0, {}
		for _ in zs do
			zc += 1
		end
		for r in regs do
			table.insert(rl, r)
		end
		table.sort(rl)
		print(
			string.format(
				"%-24s life %5.1f lay %5.1f %s %s %s %s z%d cmds %2d reach %5.1f area %7d [%s]",
				n,
				fx.lifetime,
				fx.layer,
				if still then "still" elseif turned then "turns" else "NONE ",
				if tint then "one" elseif usescolor then "MIXED" else "fixed",
				if varied then "VARIED" else "-",
				if lifeok then "-" else "LIFE",
				zc,
				most,
				reach,
				area,
				table.concat(rl, ",")
			)
		)
	end)
	if not ok then
		print(string.format("%-24s ERR %s", n, string.sub(tostring(err), 1, 90)))
	end
end
