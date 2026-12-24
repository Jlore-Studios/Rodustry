--!strict
-- Rodustry: original file (GPL-3.0).
-- How a player of tools/rounds plays Hex PvP. A style is a table of numbers: how often they think, what they build and send,
-- and when they go. STYLES has them by name.
local Ground = require("./Ground")
local Groups: any = require("../../src/core/gen/Groups")
local Player = require("./Player")
local Vars: any = require("../../src/core/Vars")

local Hex = {}
Hex.__index = Hex

export type Style = {
	-- Ticks between two decisions.
	thinks: number,
	-- Rows of drills in the first hex, by item, in order.
	mines: { string },
	drill: string,
	smelters: number,
	-- Solar panels, and not only generators beside the coal.
	solar: boolean,
	-- What the factories make, one factory each, and whether a reconstructor stands in front of them.
	makes: { string },
	upgrades: boolean,
	-- Turrets: which, and how many in each hex, and what they shoot.
	turrets: { { block: string, item: string?, count: number } },
	-- How many units go at once. 0 never attacks.
	band: number,
	-- Turrets at the edge of a hex that reach the next core, this many: 0 for none.
	snipers: number,
	sniper: string,
	-- Of a thousand decisions while they have lost half of their hexes, how many are to leave the round.
	quits: number,
}

local FACTORY = {
	dagger = "ground-factory",
	crawler = "ground-factory",
	nova = "ground-factory",
	flare = "air-factory",
	mono = "air-factory",
}
-- What a unit becomes in an additive reconstructor.
local BETTER = { dagger = "mace", crawler = "atrax", nova = "pulsar", flare = "horizon", mono = "poly" }

local ALL = { "copper", "lead", "sand", "titanium", "coal", "copper", "lead" }

local function with(changes: { [string]: any }): Style
	local out: any = {
		thinks = 60,
		mines = ALL,
		drill = "mechanical-drill",
		smelters = 1,
		solar = true,
		makes = { "dagger" },
		upgrades = false,
		turrets = { { block = "duo", item = "graphite", count = 4 } },
		band = 8,
		snipers = 0,
		sniper = "hail",
		quits = 0,
	}
	for name, value in changes do
		out[name] = value
	end
	return out
end

Hex.STYLES = {
	-- Does nothing at all.
	idle = with({ thinks = 1e9 }),
	-- Slow, a few drills and turrets, and seldom an attack.
	new = with({
		thinks = 480,
		mines = { "copper", "lead" },
		makes = {},
		solar = false,
		smelters = 0,
		quits = 20,
	}),
	fair = with({ thinks = 150, quits = 5 }),
	good = with({ drill = "pneumatic-drill", makes = { "dagger", "dagger" }, upgrades = true, smelters = 2 }),
	-- One kind of army each.
	dagger = with({ makes = { "dagger", "dagger" } }),
	mace = with({ upgrades = true, smelters = 2 }),
	atrax = with({ makes = { "crawler" }, upgrades = true, smelters = 2 }),
	crawler = with({ makes = { "crawler", "crawler" }, band = 12 }),
	nova = with({ makes = { "nova", "nova" } }),
	flare = with({ makes = { "flare", "flare" }, band = 12 }),
	horizon = with({ makes = { "flare" }, upgrades = true, smelters = 2, band = 5 }),
	-- Takes the next hexes with turrets at its own edge.
	sniper = with({ makes = {}, snipers = 3, smelters = 0 }),
	ripple = with({ makes = {}, snipers = 2, sniper = "ripple", smelters = 0, drill = "pneumatic-drill" }),
	-- Never attacks.
	turtle = with({
		band = 0,
		makes = {},
		turrets = { { block = "duo", item = "graphite", count = 10 }, { block = "hail", item = "graphite", count = 6 } },
	}),
} :: { [string]: Style }

export type Hex = typeof(setmetatable(
	{} :: {
		hands: Player.Player,
		style: Style,
		name: string,
		ground: Ground.Ground?,
		round: number,
		nextThink: number,
		-- What each hex of theirs has been given already: how many of its mines and turrets.
		done: { [number]: { mines: number, turrets: number } },
		-- What can't be had: no patch left, no room. It isn't tried again for a while.
		tried: { [string]: number },
		aim: number?,
		-- Who went there together, by id. Whoever is made meanwhile gathers for the next time.
		band: { [number]: boolean },
		-- How many go next: more after a band that didn't come back.
		needs: number,
		-- How many units there were last, and since when no more.
		grown: number,
		grownAt: number,
		-- What stands at the core with an unloader: its room is kept from the start.
		slots: { { what: string, plans: { Player.Plan } } },
		slotsOf: number?,
		most: number,
		quit: boolean,
	},
	Hex
))

function Hex.new(hands: Player.Player, name: string): Hex
	return setmetatable({
		hands = hands,
		style = assert(Hex.STYLES[name], name),
		name = name,
		ground = nil,
		round = 0,
		nextThink = 0,
		done = {},
		tried = {},
		aim = nil,
		band = {},
		needs = 0,
		grown = 0,
		grownAt = 0,
		slots = {},
		slotsOf = nil,
		most = 0,
		quit = false,
	}, Hex) :: any
end

type Seen = {
	now: number,
	round: number,
	team: any,
	core: any,
	cores: { any },
	hexes: { { x: number, y: number, team: string } },
}

local function count(team: any, name: string): number
	return team:data():getBuildings(Vars.content:block(name)).size
end

local function has(core: any, name: string): number
	return core.items:get(Vars.content:item(name))
end

-- Whether this can be tried, and if not, how long until it can. A thing that failed waits half a minute.
local function may(self: Hex, what: string, now: number): boolean
	return (self.tried[what] or 0) <= now
end

local function failed(self: Hex, what: string, now: number)
	self.tried[what] = now + 30 * 60
end

-- The nearest hex of another's to a core of theirs, those of nobody first when they are as near. As its number from 1.
local function nextHex(seen: Seen): number?
	local best, bestDst = nil :: number?, math.huge
	for i, hex in seen.hexes do
		if hex.team ~= seen.team.name then
			for _, core in seen.cores do
				local dst = math.sqrt((hex.x - core.tile.x) ^ 2 + (hex.y - core.tile.y) ^ 2)
				if dst < bestDst - 1 then
					best, bestDst = i, dst
				end
			end
		end
	end
	return best
end

local function army(seen: Seen): { any }
	local out = {}
	for _, unit in Groups.unit do
		if
			unit.team == seen.team
			and not unit:isPlayer()
			and unit:isCommandable()
			and unit.type.name ~= "mono"
			and unit.type.name ~= "poly"
		then
			table.insert(out, unit)
		end
	end
	return out
end

local function command(self: Hex, seen: Seen)
	local style = self.style
	if style.band == 0 then
		return
	end
	local units = army(seen)
	local aim = if self.aim ~= nil then seen.hexes[self.aim] else nil
	local going, waiting = {}, {}
	for _, unit in units do
		table.insert(if self.band[unit.id] then going else waiting, unit.id)
	end
	if aim ~= nil and aim.team == seen.team.name then
		self.aim, aim, self.needs = nil, nil, style.band
	elseif aim ~= nil and #going == 0 then
		self.aim, aim, self.needs = nil, nil, math.min(math.ceil(math.max(self.needs, style.band) * 1.5), 40)
	end
	if #units > self.grown then
		self.grownAt = seen.now
	end
	self.grown = #units
	-- Fewer go too, if no more come.
	local enough = #units >= math.max(self.needs, style.band) or (#units >= 3 and seen.now - self.grownAt > 90 * 60)
	if aim == nil and enough then
		self.aim = nextHex(seen)
		aim = if self.aim ~= nil then seen.hexes[self.aim] else nil
		table.move(waiting, 1, #waiting, #going + 1, going)
		table.clear(waiting)
		table.clear(self.band)
		for _, id in going do
			self.band[id] = true
		end
	end
	if aim ~= nil then
		self.hands:ask({ type = "commandUnits", unitIds = going, buildTarget = { x = aim.x, y = aim.y } })
	else
		waiting = table.move(going, 1, #going, #waiting + 1, waiting)
	end
	-- The others gather away from the factories' doors.
	if #waiting > 0 then
		local x, y = seen.core.x + 13 * 8, seen.core.y
		self.hands:ask({ type = "commandUnits", unitIds = waiting, posTarget = { x = x, y = y } })
	end
end

local function supply(self: Hex, seen: Seen)
	local hands = self.hands
	if #hands.errands > 0 or hands.carrying ~= nil then
		return
	end
	local function bring(build: any, item: string, least: number)
		local of = Vars.content:item(item)
		if build:acceptStack(of, 30, nil) >= least and has(seen.core, item) >= 30 then
			table.insert(hands.errands, { x = build.tile.x, y = build.tile.y, item = item, amount = 30 })
		end
	end
	local home = seen.core
	local function reach(build: any): boolean
		return build:within(home, Vars.itemTransferRange - 20)
	end
	for _, build in seen.team:data().buildings do
		if #hands.errands >= 8 then
			break
		elseif not reach(build) then
			continue
		end
		local name = build.block.name
		if name == "additive-reconstructor" then
			bring(build, "silicon", 10)
			bring(build, "graphite", 10)
		elseif name == "ground-factory" or name == "air-factory" then
			bring(build, "silicon", 10)
			bring(build, "lead", 10)
		elseif build.block.ammoTypes ~= nil and build.totalAmmo ~= nil and build.totalAmmo < 12 then
			-- What a factory's better units need isn't shot, if anything else can be.
			local spare = has(home, "graphite") >= 150
				or not build.block.ammoTypes:containsKey(Vars.content:item("copper"))
			bring(build, if spare then "graphite" else "copper", 1)
		end
	end
end

-- Generators beside the drills on coal, and wires from there to a tile near the core.
local function power(self: Hex, ground: Ground.Ground, seen: Seen, generators: number): boolean
	local plans: { Player.Plan } = {}
	local coal = Vars.content:item("coal")
	local from: any = nil
	for _, name in { "mechanical-drill", "pneumatic-drill" } do
		for _, drill in seen.team:data():getBuildings(Vars.content:block(name)) do
			local near = drill:within(seen.core, 30 * 8)
			if near and drill.dominantItem == coal and #plans < generators then
				for _, plan in ground:beside(drill, "combustion-generator", 1) do
					table.insert(plans, plan)
					from = from or drill
				end
			end
		end
	end
	if from == nil then
		return false
	end
	for _, plan in ground:wire(from.tile.x, from.tile.y, seen.core.tile.x, seen.core.tile.y) do
		table.insert(plans, plan)
	end
	self.hands:build(plans)
	return true
end

-- The next thing to build, if there is something to build it with. Returns whether they found one.
local function develop(self: Hex, ground: Ground.Ground, seen: Seen): boolean
	local style, hands, now = self.style, self.hands, seen.now
	local team, home = seen.team, seen.core
	local function put(what: string, plans: { Player.Plan }?): boolean
		if plans == nil or #plans == 0 then
			failed(self, what, now)
			return false
		end
		hands:build(plans)
		return true
	end

	if self.slotsOf ~= home:pos() then
		self.slotsOf = home:pos()
		table.clear(self.slots)
		table.clear(ground.kept)
		for i = 1, style.smelters + math.min(style.smelters, 1) do
			local what = if i == 2 then "graphite-press" else "silicon-smelter"
			local plans = ground:fed(home, what, true, 0)
			if plans ~= nil then
				ground:keep(plans, true)
				table.insert(self.slots, { what = what, plans = plans })
			end
		end
		ground:forget()
	end
	local first = self.done[home:pos()]
	local rows = if first == nil then 0 else first.mines
	-- Two rows of copper and lead first, then the army and the rest.
	for at, core in seen.cores do
		local done = self.done[core:pos()]
		if done == nil then
			done = { mines = 0, turrets = 0 }
			self.done[core:pos()] = done
		end
		-- Other hexes wait until the first one stands.
		if at > 1 and rows < #style.mines then
			break
		end
		if done.mines < #style.mines and (done.mines < 4 or at > 1 or may(self, "army", now)) then
			local item = style.mines[done.mines + 1]
			local drill = if item == "titanium" or item == "coal" then "pneumatic-drill" else style.drill
			if has(home, "graphite") < 280 and drill == "pneumatic-drill" and item ~= "titanium" then
				drill = "mechanical-drill"
			end
			if has(home, "copper") < 150 then
				return false
			end
			done.mines += 1
			-- Titanium takes a drill with graphite in it. Without any, the plans would only stand in the way of the rest.
			if item == "titanium" and has(home, "graphite") < 120 then
				continue
			end
			if put("mine", ground:mine(core, item, drill, 20)) then
				return true
			end
		end
		if done.turrets < #style.turrets and may(self, "turret", now) then
			local kind = style.turrets[done.turrets + 1]
			local plans: { Player.Plan } = {}
			local aim = nextHex(seen)
			local toX, toY = core.tile.x, core.tile.y
			if aim ~= nil then
				toX += math.round((seen.hexes[aim].x - toX) * 0.2)
				toY += math.round((seen.hexes[aim].y - toY) * 0.2)
			end
			for _ = 1, kind.count do
				local plan = ground:near(kind.block, toX, toY, 0, 9)
				if plan ~= nil then
					table.insert(plans, plan)
				end
			end
			if ground:affords(plans, 1) then
				done.turrets += 1
				if put("turret", plans) then
					return true
				end
			else
				failed(self, "turret", now)
			end
		end
	end

	if style.snipers > 0 and may(self, "sniper", now) then
		local aim = nextHex(seen)
		if aim ~= nil then
			local hex = seen.hexes[aim]
			local near, nearDst = home, math.huge
			for _, core in seen.cores do
				local dst = (core.tile.x - hex.x) ^ 2 + (core.tile.y - hex.y) ^ 2
				if dst < nearDst then
					near, nearDst = core, dst
				end
			end
			local of = Vars.content:block(style.sniper)
			local range = of.range / 8 - 0.5
			local there = 0
			for _, build in team:data():getBuildings(of) do
				if math.sqrt((build.tile.x - hex.x) ^ 2 + (build.tile.y - hex.y) ^ 2) <= range then
					there += 1
				end
			end
			if there < style.snipers then
				local midX, midY = (hex.x + near.tile.x) / 2, (hex.y + near.tile.y) / 2
				local plan = ground:near(style.sniper, midX, midY, 0, 14, 0, function(x, y)
					return math.sqrt((x - hex.x) ^ 2 + (y - hex.y) ^ 2) <= range
				end)
				if plan ~= nil and ground:affords({ plan }) then
					hands:build({ plan })
					return true
				end
				failed(self, "sniper", now)
			end
		end
	end

	-- What the army needs: power, silicon, factories and what makes them better.
	local wanted = style.smelters * 0.5 + #style.makes * 1.2 + (if style.upgrades then #style.makes * 3 else 0)
	local generators = count(team, "combustion-generator")
	local panels = count(team, "solar-panel")
	if #style.makes + style.smelters > 0 and may(self, "power", now) then
		if style.solar and panels < wanted * 60 / 7 and has(home, "silicon") > 180 and has(home, "lead") > 250 then
			local plans: { Player.Plan } = {}
			for _ = 1, 16 do
				local plan = ground:near("solar-panel", home.tile.x + 6, home.tile.y + 6, 0, 12)
				if plan ~= nil then
					table.insert(plans, plan)
				end
			end
			if panels == 0 and #plans > 0 then
				table.move(ground:wire(plans[1].x, plans[1].y, home.tile.x, home.tile.y), 1, 9, #plans + 1, plans)
			end
			if put("power", plans) then
				return true
			end
		elseif generators < (if style.solar then 3 else math.min(math.ceil(wanted), 8)) then
			if has(home, "copper") > 200 and has(home, "lead") > 150 and power(self, ground, seen, 3) then
				return true
			end
			failed(self, "power", now)
		end
	end
	generators += panels
	if generators > 0 and may(self, "wires", now) then
		self.tried.wires = now + 10 * 60
		if put("wires", ground:unwired()) then
			return true
		end
	end
	if generators > 0 then
		local unloads = has(home, "titanium") >= 25 and has(home, "silicon") >= 30
		local slot = self.slots[1]
		if slot ~= nil and unloads and ground:affords(slot.plans, 1) then
			table.remove(self.slots, 1)
			ground:keep(slot.plans, false)
			hands:build(slot.plans)
			return true
		end
		for i, unit in style.makes do
			local kind = FACTORY[unit]
			local factories = count(team, "ground-factory") + count(team, "air-factory")
			if factories < i and #self.slots == 0 and may(self, "factory", now) then
				local plan =
					ground:factory(kind, home.tile.x, home.tile.y, if style.upgrades then 4 else 2, { unit = unit })
				if plan == nil or not ground:affords({ plan }, 1.1) then
					failed(self, "factory", now)
				else
					hands:build({ plan })
					return true
				end
			end
		end
	end
	if style.upgrades and may(self, "better", now) then
		for _, name in { "ground-factory", "air-factory" } do
			for _, factory in team:data():getBuildings(Vars.content:block(name)) do
				local r = factory.rotation
				local x = factory.tile.x + ({ 3, 0, -3, 0 })[r + 1]
				local y = factory.tile.y + ({ 0, 3, 0, -3 })[r + 1]
				local tile = Vars.world:tile(x, y)
				local plan: Player.Plan = { x = x, y = y, block = "additive-reconstructor", rotation = r }
				if tile ~= nil and tile:block().name ~= "additive-reconstructor" and ground:affords({ plan }, 1.2) then
					hands:build({ plan })
					failed(self, "better", now)
					return true
				end
			end
		end
	end
	return false
end

-- What they dig by hand while nothing else is to do: what they have least of, near the core.
local function dig(self: Hex, seen: Seen)
	local best: any, least = nil, math.huge
	local core = seen.core
	for _, name in { "copper", "lead", "sand" } do
		local item = Vars.content:item(name)
		local ore = Vars.indexer:findClosestOre(core.x, core.y, item)
		if ore ~= nil and core:within(ore, 200) and core.items:get(item) < least then
			best, least = ore, core.items:get(item)
		end
	end
	self.hands.mining = best
	if best ~= nil then
		self.hands.goalX, self.hands.goalY = (core.x + best.x * 8) / 2, (core.y + best.y * 8) / 2
	end
end

local function threat(seen: Seen): any?
	for _, unit in Groups.unit do
		if unit.team ~= seen.team and unit.team.id ~= 0 then
			for _, core in seen.cores do
				if unit:within(core, 180) then
					return unit
				end
			end
		end
	end
	return nil
end

-- Decides what to do now. Returns true to leave the round.
function Hex.think(self: Hex, now: number, round: number, hexes: { { x: number, y: number, team: string } }): boolean
	if round ~= self.round then
		self.round, self.ground, self.nextThink, self.aim, self.most, self.quit = round, nil, 0, nil, 0, false
		self.band, self.needs = {}, 0
		table.clear(self.done)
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
	local cores: { any } = {}
	for _, one in body.team:cores() do
		table.insert(cores, one)
	end
	local seen: Seen = { now = now, round = round, team = body.team, core = cores[1], cores = cores, hexes = hexes }
	self.most = math.max(self.most, #cores)
	if #cores * 2 <= self.most and self.most > 1 and self.hands.rand:randomInt(999) < self.style.quits then
		return true
	end

	local ground = self.ground
	if ground == nil or ground.team ~= body.team then
		ground = Ground.new(body.team)
		self.ground = ground
	end
	assert(ground ~= nil, "a ground")
	self.hands.target = threat(seen)
	if not self.hands:busy() then
		ground:forget()
		develop(self, ground, seen)
	end
	supply(self, seen)
	dig(self, seen)
	command(self, seen)
	return false
end

Hex.BETTER = BETTER

return Hex
