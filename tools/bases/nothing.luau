--!strict
-- Rodustry: original file (GPL-3.0).
-- Which updates of buildings leave everything as it was: for tools/bases/battle, which looks for what could rest and doesn't. An update
-- that only counts a timer or a charge on is one that could, too, so it says which fields those are that changed.
local OUTSIDE = {
	block = true,
	team = true,
	tile = true,
	proximity = true,
	graph = true,
	watch = true,
	watchKinds = true,
	index__build = true,
	near = true,
	linksAt = true,
	belt = true,
	tail = true,
	trusts = true,
	followers = true,
	-- which counts down for ever
	timeScaleDuration = true,
}

local function own(value: any): boolean
	return type(value) == "table" and (getmetatable(value) == nil or (value.id == nil and value.updateTile == nil))
end

local function read(from: { [any]: any }, into: { [string]: any }, path: string, depth: number)
	for key, value in from do
		if not OUTSIDE[key] then
			local at = if path == "" then tostring(key) else `{path}.{key}`
			into[at] = value
			if depth < 3 and own(value) then
				read(value, into, at, depth + 1)
			end
		end
	end
end

return function(load: (path: string) -> any): any
	local builds = load("src/core/gen/Groups").build
	local self = { updates = {}, same = {}, little = {}, says = {} } :: any
	local depth = 0
	-- Plays a tick with every class's update held to what it changed.
	function self.watch(_: any, play: () -> ())
		local wrapped: { [any]: any } = {}
		for _, build in builds do
			local class = getmetatable(build)
			if wrapped[class] == nil then
				local update = class.update
				wrapped[class] = rawget(class, "update") or false
				class.update = function(at: any)
					if depth > 0 then
						update(at)
						return
					end
					local before, after = {}, {}
					read(at, before, "", 0)
					depth += 1
					update(at)
					depth -= 1
					read(at, after, "", 0)
					local changed = {}
					for field, value in after do
						local was = before[field]
						if was ~= value and (was == was or value == value) then
							table.insert(changed, field)
						end
					end
					local name = at.block.name
					self.updates[name] = (self.updates[name] or 0) + 1
					if #changed == 0 then
						self.same[name] = (self.same[name] or 0) + 1
						-- whether it could rest, and only wasn't asked yet
						local ticks = if at.idleFor ~= nil then at:idleFor(true) else -1
						local says = if ticks < 0 then "never rests" elseif ticks < 4 then "says no" else "could rest"
						local key = `{name} {says}`
						self.says[key] = (self.says[key] or 0) + 1
					elseif #changed <= 3 then
						table.sort(changed)
						local key = `{name}: {table.concat(changed, " ")}`
						self.little[key] = (self.little[key] or 0) + 1
					end
				end
			end
		end
		play()
		for class, update in wrapped do
			class.update = update or nil
		end
	end
	return self
end
