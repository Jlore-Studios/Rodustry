--!strict
-- Rodustry: original file (GPL-3.0).
-- How long the buildings' updates take, by kind of block: a clock around the `update` of each class of building, whoever
-- calls it. What the clock costs is taken off. A server's (tools/bases) and a client's (tools/frame/meter, BY=kind).
local kinds = {}

type Kind = { name: string, count: number, seconds: number }

local clock = os.clock

-- What a call through the clock costs that the clock itself sees.
local function overhead(): number
	local least = math.huge
	for _ = 1, 5 do
		local sum = 0
		for _ = 1, 20000 do
			local began = clock()
			sum += clock() - began
		end
		least = math.min(least, sum / 20000)
	end
	return least
end

-- Plays with the clocks on, and returns the kinds, the most time first. `updates` in all, not for each tick.
function kinds.measure(builds: any, play: () -> ()): { Kind }
	local found: { [string]: Kind } = {}
	local own: { [any]: any } = {}
	local wrapped: { any } = {}
	for _, build in builds do
		local class = getmetatable(build)
		if own[class] ~= nil then
			continue
		end
		local update = class.update
		own[class] = rawget(class, "update") or false
		table.insert(wrapped, class)
		class.update = function(self: any)
			local began = clock()
			update(self)
			local took = clock() - began
			local name = self.block.name
			local kind = found[name]
			if kind == nil then
				kind = { name = name, count = 0, seconds = 0 }
				found[name] = kind
			end
			kind.count += 1
			kind.seconds += took
		end
	end
	play()
	for _, class in wrapped do
		class.update = own[class] or nil
	end
	local cost = overhead()
	local sorted: { Kind } = {}
	for _, kind in found do
		kind.seconds = math.max(kind.seconds - kind.count * cost, 0)
		table.insert(sorted, kind)
	end
	table.sort(sorted, function(a, b): boolean
		return if a.seconds == b.seconds then a.name < b.name else a.seconds > b.seconds
	end)
	return sorted
end

-- Prints them, for each of `ticks` ticks or frames: how many updates, ms, and us an update.
function kinds.print(sorted: { Kind }, ticks: number, most: number)
	print(string.format("  %-26s %9s %9s %9s", "by kind", "updates", "ms", "us each"))
	local rest, count, seconds, updates = 0, 0, 0, 0
	for i, kind in sorted do
		seconds += kind.seconds
		updates += kind.count
		if i <= most then
			print(
				string.format(
					"  %-26s %9.0f %9.2f %9.1f",
					kind.name,
					kind.count / ticks,
					kind.seconds / ticks * 1000,
					kind.seconds / kind.count * 1e6
				)
			)
		else
			rest += kind.seconds
			count += kind.count
		end
	end
	if count > 0 then
		local name = `{#sorted - most} more`
		print(string.format("  %-26s %9.0f %9.2f", name, count / ticks, rest / ticks * 1000))
	end
	print(string.format("  %-26s %9.0f %9.2f", "all", updates / ticks, seconds / ticks * 1000))
end

return table.freeze(kinds)
