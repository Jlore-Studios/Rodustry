--!strict
-- Rodustry: original file (GPL-3.0).
-- Holds the buildings that rest (src/core/entities/Idle.luau) to their updates: from here on nothing is passed over. Each update
-- that would have been is done, and what it changed has to be what catchUp makes of the building, to the bit. It may take
-- nothing from the random source, and touch nothing outside of the building that anybody watches.
export type Checked = {
	-- By block and field: how many updates were wrong there, and one of them.
	wrong: { [string]: { count: number, first: string } },
	-- By block: how many updates were checked.
	checked: { [string]: number },
	print: (self: Checked) -> (),
	stop: (self: Checked) -> (),
}

-- What leads out of a building, and what upstream has no part in.
local OUTSIDE = {
	block = true,
	team = true,
	tile = true,
	proximity = true,
	graph = true,
	watch = true,
	index__build = true,
	near = true,
	linksAt = true,
	-- what a conveyor keeps of its rest (BeltRest.luau)
	belt = true,
	tail = true,
	trusts = true,
	followers = true,
	-- and where its items are while it works, which holds those of all others (BeltFlow.luau)
	flow = true,
	flowSlot = true,
	flowAway = true,
	openers = true,
	-- what a turret keeps of its rest (AimRest.luau)
	follows = true,
	mark = true,
	onto = true,
}

-- Whether a building's table is its own, and not another building, a kind of item or a class.
local function own(value: any): boolean
	return type(value) == "table" and (getmetatable(value) == nil or (value.id == nil and value.updateTile == nil))
end

-- Every value in it by its path, three tables deep.
local function read(from: { [any]: any }, into: { [string]: any }, path: string, depth: number)
	for key, value in from do
		if not OUTSIDE[key] then
			local at = `{path}.{key}`
			into[at] = value
			if depth < 3 and own(value) then
				read(value, into, at, depth + 1)
			end
		end
	end
end

-- Has it hold what read found. A field that wasn't there is taken away.
local function write(to: { [any]: any }, from: { [string]: any }, path: string, depth: number)
	-- The keys first, since some are taken away. table.clone would refuse a tile under a building: its class is protected (Tile.luau).
	local keys = {}
	for key in to do
		table.insert(keys, key)
	end
	for _, key in keys do
		if not OUTSIDE[key] then
			local at = `{path}.{key}`
			local was = from[at]
			to[key] = was
			if depth < 3 and own(was) then
				write(was, from, at, depth + 1)
			end
		end
	end
end

return function(load: (path: string) -> any): Checked
	local Idle, Mathf = load("src/core/entities/Idle"), load("src/core/arc/math/Mathf")
	local self: Checked
	self = {
		wrong = {},
		checked = {},
		stop = function()
			Idle.check = nil
		end,
		print = function()
			for name, count in self.checked do
				print(`  {name}: {count} updates checked`)
			end
			for name, at in self.wrong do
				print(`  WRONG {name}, {at.count} times: {at.first}`)
			end
			if next(self.wrong) == nil then
				print("  every update passed over would have done what is made up for it")
			end
		end,
	}
	local function wrong(name: string, field: string, message: string)
		local key = name .. field
		local held = self.wrong[key]
		if held == nil then
			self.wrong[key] = { count = 1, first = message }
		else
			held.count += 1
		end
	end

	Idle.check = function(build: any, idle: any)
		local place = build.index__build + 1
		local name = build.block.name
		self.checked[name] = (self.checked[name] or 0) + 1
		local before: { [string]: any } = {}
		read(build, before, "", 0)
		local rand = Mathf.rand
		local seeds = { rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo }

		-- What it says that it takes.
		local draw = idle.draws[place]
		if draw then
			if Idle.drawn(draw) then
				-- It comes up, and the building would have woken.
				build:update()
				idle.since[place], idle.boosts[place] = idle.pass, idle.pass
				Idle.wake(build)
				return
			end
			local after = { rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo }
			rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo = seeds[1], seeds[2], seeds[3], seeds[4]
			seeds = after
		end

		build:update()

		if
			rand.seed0hi ~= seeds[1]
			or rand.seed0lo ~= seeds[2]
			or rand.seed1hi ~= seeds[3]
			or rand.seed1lo ~= seeds[4]
		then
			wrong(name, "", "took from the random source")
		end
		if idle.untils[place] <= 0 then
			wrong(name, "", "changed something that it watches")
			return
		end
		local after: { [string]: any } = {}
		read(build, after, "", 0)
		write(build, before, "", 0)
		idle.since[place], idle.boosts[place] = idle.pass - 1, idle.pass - 1
		idle.at = place
		Idle.settle(idle, build, place)
		local made: { [string]: any } = {}
		read(build, made, "", 0)
		write(build, after, "", 0)
		for field, value in after do
			local got = made[field]
			if got ~= value and (got == got or value == value) then
				wrong(name, field, `{field} was {before[field]}, is {value}, and {got} was made of it`)
			end
		end
	end
	return self
end
