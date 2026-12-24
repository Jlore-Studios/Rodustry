--!strict
-- Rodustry: original file (GPL-3.0).
-- How a player of tools/rounds plays Tower Defense. All share one core, so each does what the team has least of: rows of
-- drills first, then turrets where they reach most of the path, and what these shoot, carried by hand from the core.
local Ground = require("./Ground")
local Player = require("./Player")
local Vars: any = require("../../src/core/Vars")

local Tower = {}
Tower.__index = Tower

export type Style = {
	thinks: number,
	-- The rows of drills that the team should have, by item, in order.
	mines: { string },
	-- Turrets in the order of preference: the first that the core can pay is built.
	turrets: { string },
	-- Whether they look for the best place, or take one near the core.
	sees: boolean,
	-- Of a thousand decisions, how many are to call a vote for another's block, and to leave.
	votes: number,
	quits: number,
	-- Presses and smelters at the core.
	presses: number,
	smelters: number,
	-- How many duos the team has at most before these players build no more, but for those along belts.
	duos: number,
	-- Rows of duos along a belt from the core, for the whole team, and what it carries.
	belts: { string },
	-- What factories make, standing by the path.
	makes: string?,
}

local ORES = { "copper", "lead", "titanium", "coal", "copper", "sand", "copper", "lead", "coal", "copper" }

local function with(changes: { [string]: any }): Style
	local out: any = {
		thinks = 90,
		mines = ORES,
		turrets = { "ripple", "salvo", "lancer", "hail", "duo" },
		sees = true,
		votes = 2,
		quits = 0,
		presses = 2,
		smelters = 1,
		duos = 1e9,
		belts = {},
		makes = nil,
	}
	for name, value in changes do
		out[name] = value
	end
	return out
end

Tower.STYLES = {
	idle = with({ thinks = 1e9 }),
	new = with({
		thinks = 420,
		mines = { "copper", "lead" },
		turrets = { "duo" },
		sees = false,
		votes = 10,
		quits = 4,
		presses = 0,
		smelters = 0,
	}),
	fair = with({ thinks = 200, turrets = { "lancer", "hail", "duo" }, votes = 5, quits = 1, presses = 1 }),
	good = with({}),
	-- One kind of turret each.
	duo = with({ turrets = { "duo" }, votes = 0 }),
	hail = with({ turrets = { "hail" }, votes = 0 }),
	lancer = with({ turrets = { "lancer" }, votes = 0, smelters = 2, presses = 0 }),
	arc = with({ turrets = { "arc" }, votes = 0, smelters = 2, presses = 0 }),
	salvo = with({ turrets = { "salvo", "duo" }, votes = 0 }),
	ripple = with({ turrets = { "ripple", "duo" }, votes = 0 }),
	-- As a player who knows the game: belts past rows of duos, and what else is good once there is enough for it.
	belt = with({ belts = { "copper", "graphite", "copper" }, votes = 0 }),
	-- One belt of duos to begin with, then silicon, and lancers with the power they take.
	power = with({
		mines = { "copper", "lead", "titanium", "coal", "sand", "copper", "coal", "sand", "lead" },
		turrets = { "lancer", "duo" },
		duos = 8,
		belts = { "copper" },
		presses = 0,
		smelters = 3,
		votes = 0,
	}),
	mace = with({ turrets = { "duo" }, votes = 0, smelters = 2, makes = "dagger" }),
} :: { [string]: Style }

-- What a turret shoots, the best first.
local AMMO: { [string]: { string } } = {
	duo = { "graphite", "silicon", "copper" },
	hail = { "graphite" },
	salvo = { "graphite", "silicon", "copper" },
	ripple = { "graphite" },
}
-- What each takes of power, in panels.
local PANELS: { [string]: number } = { lancer = 10, arc = 4 }

export type Tower = typeof(setmetatable(
	{} :: {
		hands: Player.Player,
		style: Style,
		name: string,
		index: number,
		ground: Ground.Ground?,
		round: number,
		nextThink: number,
		tried: { [string]: number },
		slots: { { Player.Plan } }?,
		-- A vote that is on, and what they said to it.
		vote: { x: number, y: number, mine: boolean, said: boolean }?,
		opened: { x: number, y: number }?,
		away: number,
	},
	Tower
))

function Tower.new(hands: Player.Player, name: string, index: number): Tower
	return setmetatable({
		hands = hands,
		style = assert(Tower.STYLES[name], name),
		name = name,
		index = index,
		ground = nil,
		round = 0,
		nextThink = 0,
		tried = {},
		slots = nil,
		vote = nil,
		opened = nil,
		away = 0,
	}, Tower) :: any
end

-- What the team plans, each round, for all of its players: rows of drills begun, by item, and the places a turret's range
-- reaches most of the path from, best first. They talk to each other, as friends do.
type Shared = {
	round: number,
	rows: { [string]: number },
	places: { [string]: { { x: number, y: number, score: number } } },
	ground: Ground.Ground?,
	-- Whether somebody sees to what stands at the core.
	slots: boolean,
	-- The belts begun, and the turrets along them that aren't built yet.
	belts: number,
	belt: { belt: { Player.Plan }, guns: { Player.Plan } }?,
	guns: { Player.Plan },
	-- The silicon that is spoken for.
	saves: number,
}
local shared: Shared =
	{ round = 0, rows = {}, places = {}, ground = nil, slots = false, belts = 0, guns = {}, saves = 0 }

local function count(team: any, name: string): number
	return team:data():getBuildings(Vars.content:block(name)).size
end

local function has(core: any, name: string): number
	return core.items:get(Vars.content:item(name))
end

-- How much of the path each place's range covers, from every third tile.
local function placesOf(mode: any, name: string, core: any): { { x: number, y: number, score: number } }
	local known = shared.places[name]
	if known ~= nil then
		return known
	end
	local range = Vars.content:block(name).range
	local path = mode.path
	local points: { { number } } = {}
	for along = 0, path.length, 16 do
		local x, y = path:point(along)
		table.insert(points, { x, y })
	end
	local out: { { x: number, y: number, score: number } } = {}
	for y = 2, Vars.world:height() - 3, 3 do
		for x = 2, Vars.world:width() - 3, 3 do
			local far = math.sqrt((x - core.tile.x) ^ 2 + (y - core.tile.y) ^ 2)
			if path:covers(x, y, mode.config.pathReach + 1) or far > 48 then
				continue
			end
			local score = 0
			for _, point in points do
				if (point[1] - x * 8) ^ 2 + (point[2] - y * 8) ^ 2 <= range * range then
					score += 1
				end
			end
			-- Nearer to the core is less to fly.
			table.insert(out, { x = x, y = y, score = score - far / 12 })
		end
	end
	table.sort(out, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return if a.x ~= b.x then a.x < b.x else a.y < b.y
	end)
	shared.places[name] = out
	return out
end

local function may(self: Tower, what: string, now: number): boolean
	return (self.tried[what] or 0) <= now
end

local function supply(self: Tower, team: any, core: any)
	local hands = self.hands
	if #hands.errands > 0 or hands.carrying ~= nil then
		return
	end
	local wanting: { { build: any, item: string, left: number } } = {}
	for _, build in team:data().buildings do
		local name = build.block.name
		local ammo = AMMO[name]
		if ammo ~= nil and build.totalAmmo ~= nil then
			for _, item in ammo :: { string } do
				-- Some graphite and silicon is for the drills on titanium and the unloaders.
				if has(core, item) >= (if item == "graphite" then 130 elseif item == "silicon" then 160 else 40) then
					if build:acceptStack(Vars.content:item(item), 30, nil) > 0 then
						table.insert(wanting, { build = build, item = item, left = build.totalAmmo })
					end
					break
				end
			end
		elseif
			name == "ground-factory"
			and build.items:get(Vars.content:item("silicon")) < 10
			and has(core, "silicon") > 20
		then
			table.insert(wanting, { build = build, item = "silicon", left = 0 })
			table.insert(wanting, { build = build, item = "lead", left = 0 })
		elseif name == "additive-reconstructor" then
			for _, item in { "silicon", "graphite" } do
				if build.items:get(Vars.content:item(item)) < 40 and has(core, item) > 30 then
					table.insert(wanting, { build = build, item = item, left = 1 })
				end
			end
		end
	end
	if #wanting == 0 then
		return
	end
	-- The emptiest first, and each player others.
	table.sort(wanting, function(a, b)
		return if a.left ~= b.left then a.left < b.left else a.build.id < b.build.id
	end)
	for _ = 1, 3 do
		local one = wanting[math.min(#wanting, hands.rand:randomInt(math.max(#wanting // 3, 1)) + 1)]
		table.insert(hands.errands, { x = one.build.tile.x, y = one.build.tile.y, item = one.item, amount = 30 })
	end
end

-- Whether a row of drills is still to be begun.
function Tower.lacks(self: Tower): boolean
	local begun: { [string]: number } = {}
	for _, item in self.style.mines do
		begun[item] = (begun[item] or 0) + 1
		if (shared.rows[item] or 0) < begun[item] then
			return true
		end
	end
	return false
end

local function develop(self: Tower, ground: Ground.Ground, mode: any, team: any, core: any, now: number): boolean
	local style, hands = self.style, self.hands
	-- The next row of drills that the team lacks.
	local turrets = 0
	for _, name in { "duo", "hail", "lancer", "arc", "salvo", "ripple" } do
		turrets += count(team, name)
	end
	-- The turrets along the belts first: they are fed by themselves.
	if #shared.guns > 0 then
		local plans = {}
		while #plans < 4 and shared.guns[1] ~= nil do
			local plan = table.remove(shared.guns, 1) :: Player.Plan
			table.insert(plans, plan)
			if not ground:affords(plans, 1.1) then
				table.insert(shared.guns, 1, table.remove(plans) :: Player.Plan)
				break
			end
		end
		if #plans > 0 then
			hands:build(plans)
			return true
		end
	end
	-- Room for the next belt is found before anything else takes it, and it is built once the core has what its unloader costs.
	local carries = style.belts[shared.belts + 1]
	if carries ~= nil and shared.belt == nil and (shared.belts == 0 or not self:lacks()) then
		local range = Vars.content:block("duo").range
		local points: { { number } } = {}
		for along = 0, mode.path.length, 16 do
			local x, y = mode.path:point(along)
			table.insert(points, { x, y })
		end
		local belt, guns = ground:battery(core, "duo", carries, 24, function(x: number, y: number): number
			local sum = 0
			for _, point in points do
				if (point[1] - x * 8) ^ 2 + (point[2] - y * 8) ^ 2 <= range * range then
					sum += 1
				end
			end
			return sum
		end)
		shared.belt = { belt = belt or {}, guns = guns or {} }
	end
	if
		shared.belt ~= nil
		and carries ~= nil
		and (shared.rows.copper or 0) > 0
		and has(core, carries) >= 200
		and ground:affords({ { x = 0, y = 0, block = "unloader" } })
	then
		shared.belts += 1
		shared.guns = shared.belt.guns
		hands:build(shared.belt.belt)
		shared.belt = nil
		return true
	end
	local lacks = false
	local begun: { [string]: number } = {}
	for at, item in style.mines do
		begun[item] = (begun[item] or 0) + 1
		if (shared.rows[item] or 0) < begun[item] then
			lacks = true
			-- Two turrets before the third row, six before the sixth.
			if turrets < (if at > 5 then 8 elseif at > 2 then 2 else 0) or not may(self, "mine", now) then
				break
			end
			local drill = if item == "titanium" or item == "coal" then "pneumatic-drill" else "mechanical-drill"
			if has(core, "copper") < 200 or (drill == "pneumatic-drill" and has(core, "graphite") < 70) then
				self.tried.mine = now + 600
				break
			end
			shared.rows[item] = begun[item]
			local plans = ground:mine(core, item, drill, 45)
			if plans ~= nil then
				hands:build(plans)
				return true
			end
			self.tried.mine = now + 300
			break
		end
	end

	-- Presses and smelters stand at the core, with an unloader.
	if self.slots == nil and not shared.slots and style.presses + style.smelters > 0 then
		shared.slots = true
		self.slots = {}
		for i = 1, style.presses + style.smelters do
			local plans = ground:fed(core, if i <= style.presses then "graphite-press" else "silicon-smelter", true, 0)
			if plans ~= nil then
				ground:keep(plans, true)
				table.insert(self.slots :: any, plans)
			end
		end
	end
	local slots = self.slots
	if slots ~= nil then
		shared.saves = if #slots > 0 then 60 + #slots * 50 else 0
	end
	if slots ~= nil and slots[1] ~= nil and has(core, "coal") > 20 and ground:affords(slots[1]) then
		local plans = table.remove(slots, 1) :: { Player.Plan }
		ground:keep(plans, false)
		if plans[1].block == "silicon-smelter" then
			for _ = 1, 6 do
				local panel = ground:near("solar-panel", core.tile.x, core.tile.y, 4, 14)
				if panel ~= nil then
					table.insert(plans, panel)
				end
			end
			table.move(ground:wire(core.tile.x, core.tile.y, plans[1].x, plans[1].y), 1, 9, #plans + 1, plans)
		end
		hands:build(plans)
		return true
	end

	if may(self, "wires", now) and count(team, "solar-panel") > 0 then
		self.tried.wires = now + 10 * 60
		local plans = ground:unwired()
		if #plans > 0 and ground:affords(plans) then
			hands:build(plans)
			return true
		end
	end

	if style.makes ~= nil and may(self, "factory", now) and count(team, "ground-factory") < 3 then
		local best = placesOf(mode, "duo", core)[1]
		local plan = ground:factory("ground-factory", best.x, best.y, 4, { unit = style.makes })
		if plan ~= nil and ground:affords({ plan }, 1.3) then
			local plans = { plan }
			for _ = 1, 12 do
				local panel = ground:near("solar-panel", plan.x, plan.y, 3, 12)
				if panel ~= nil then
					table.insert(plans, panel)
				end
			end
			table.move(ground:wire(plan.x, plan.y, plans[2].x, plans[2].y), 1, 9, #plans + 1, plans)
			hands:build(plans)
			self.tried.factory = now + 60 * 60
			return true
		end
		self.tried.factory = now + 15 * 60
	end

	-- While rows are missing, and unless enemies are at the core's door, some is saved for them.
	if style.sees and lacks and turrets >= 2 + Vars.state.wave * 2 and has(core, "copper") < 900 then
		return false
	end
	for _, name in style.turrets do
		if name == "duo" and count(team, "duo") >= style.duos then
			continue
		end
		local ammo = AMMO[name]
		local plan: Player.Plan? = { x = 0, y = 0, block = name }
		local fed = ammo == nil
		for _, item in ammo or {} :: { string } do
			fed = fed or has(core, item) >= (if item == "graphite" then 160 else 60)
		end
		if not fed or not ground:affords({ plan :: Player.Plan }, 1.2) then
			continue
		end
		plan = nil
		if style.sees then
			-- One of the best places that are left.
			local places = placesOf(mode, name, core)
			local skip = hands.rand:randomInt(3)
			for i = 1, math.min(#places, 250) do
				local place = places[i]
				if ground:fits(name, place.x, place.y) then
					if skip == 0 then
						plan = ground:take({ x = place.x, y = place.y, block = name })
						break
					end
					skip -= 1
				end
			end
		else
			plan = ground:near(name, core.tile.x, core.tile.y, 4, 14)
		end
		if plan == nil then
			continue
		end
		local plans = { plan }
		local panels = PANELS[name]
		if panels ~= nil then
			-- What stands at the core needs some for its unloaders and smelters first.
			if has(core, "silicon") < shared.saves then
				continue
			end
			if not ground:affords({ plan, { x = 0, y = 0, block = "solar-panel" } }, 1.5) then
				continue
			end
			for _ = 1, panels do
				local panel = ground:near("solar-panel", plan.x, plan.y, 1, 9)
				if panel ~= nil then
					table.insert(plans, panel)
				end
			end
			local node = ground:near("power-node", plan.x, plan.y, 1, 5)
			if node ~= nil then
				table.insert(plans, node)
			end
		end
		hands:build(plans)
		return true
	end
	return false
end

-- What the brain hears of the round.
function Tower.hear(self: Tower, event: any)
	if event.type == "breakVote" then
		self.vote =
			{ x = event.x, y = event.y, mine = event.player == self.hands.id, said = event.player == self.hands.id }
	elseif event.type == "breakVoteOver" then
		if event.passed and event.player == self.hands.id then
			self.opened = { x = event.x, y = event.y }
		end
		self.vote = nil
	end
end

local function votes(self: Tower, team: any)
	local hands = self.hands
	local vote = self.vote
	if vote ~= nil then
		if not vote.said and hands.rand:randomInt(2) > 0 then
			vote.said = true
			hands:ask({ type = "castBreakVote", yes = hands.rand:randomInt(2) > 0 })
		end
	elseif self.opened ~= nil then
		hands:build({ { x = self.opened.x, y = self.opened.y, breaking = true } })
		self.opened = nil
	elseif hands.rand:randomInt(999) < self.style.votes then
		local all = team:data():getBuildings(Vars.content:block("duo"))
		if all.size > 0 then
			local build = all:get(hands.rand:randomInt(all.size - 1))
			hands:ask({ type = "breakVote", tile = { x = build.tile.x, y = build.tile.y } })
		end
	end
end

-- Decides what to do now. Returns true to leave the round.
function Tower.think(self: Tower, now: number, round: number, mode: any): boolean
	if shared.round ~= round then
		shared = { round = round, rows = {}, places = {}, ground = nil, slots = false, belts = 0, guns = {}, saves = 0 }
	end
	if round ~= self.round then
		self.round, self.ground, self.nextThink, self.slots, self.vote, self.opened = round, nil, 0, nil, nil, nil
		table.clear(self.tried)
		self.hands:reset()
	end
	if now < self.nextThink then
		return false
	end
	self.nextThink = now + self.style.thinks
	local body = self.hands:body()
	local core = if body == nil then nil else body.team:core()
	if core == nil or self.name == "idle" then
		return false
	end
	if self.hands.rand:randomInt(999) < self.style.quits then
		return true
	end
	-- One ground for all, so that none plans where another does.
	local ground = shared.ground
	if ground == nil then
		ground = Ground.new(body.team)
		shared.ground = ground
	end
	assert(ground ~= nil, "a ground")
	if not self.hands:busy() then
		develop(self, ground, mode, body.team, core, now)
	end
	supply(self, body.team, core)
	votes(self, body.team)

	-- By hand, near the core.
	local ore, least = nil :: any, math.huge
	for _, name in { "copper", "lead" } do
		local item = Vars.content:item(name)
		local found = Vars.indexer:findClosestOre(core.x, core.y, item)
		if found ~= nil and core:within(found, 210) and core.items:get(item) < least then
			ore, least = found, core.items:get(item)
		end
	end
	self.hands.mining = ore
	if ore ~= nil then
		self.hands.goalX, self.hands.goalY = (core.x + ore.x * 8) / 2, (core.y + ore.y * 8) / 2
	end
	return false
end

return Tower
