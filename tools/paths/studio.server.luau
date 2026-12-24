--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/paths in Studio: plays two of the bench's scenes with the code of before and of now, a tick each in turn, and prints what finding
-- the way takes of each tick. The place has both codes, and nothing of the game's client:
--
--   sh tools/before.sh origin/main && rojo build tools/paths/studio.project.json -o build/Paths.rbxl
--
-- Open it in Studio, press Run (F8), and read the output, a minute or two later.
--# selene: allow(undefined_variable)
local TICKS = 100
local SCENES = { "hex", "serpulo" }

type Side = { ways: { number }, all: { number }, step: (tick: number) -> (), hash: () -> string, stop: () -> () }
-- within: the ms that finding the way has taken since it was last 0.
type Code = { name: string, within: number, scene: (name: string) -> any }

-- Both pathfinders do their passes as listeners of one trigger, which they add once, for all worlds. So this has to come before anything
-- else of the code is loaded.
local function code(name: string, Events: any, EventType: any, scene: (name: string) -> any): Code
	local self: Code = { name = name, within = 0, scene = scene }
	local run = Events.run
	function Events.run(event: any, listener: () -> ())
		if
			event == EventType.Trigger.afterGameUpdate
			and string.find(debug.info(2, "s"), "Pathfinder", 1, true) ~= nil
		then
			run(event, function()
				local began = os.clock()
				listener()
				self.within += (os.clock() - began) * 1000
			end)
			return
		end
		run(event, listener)
	end
	return self
end

local codes = {
	code(
		"before",
		require("./before/src/core/arc/Events"),
		require("./before/src/core/game/EventType"),
		function(name: string): any
			return if name == "hex"
				then require("./before/bench/scenarios/hex")
				else require("./before/bench/scenarios/serpulo") :: any
		end
	),
	code(
		"now",
		require("./now/src/core/arc/Events"),
		require("./now/src/core/game/EventType"),
		function(name: string): any
			return if name == "hex"
				then require("./now/bench/scenarios/hex")
				else require("./now/bench/scenarios/serpulo") :: any
		end
	),
}

local function side(of: Code, name: string): Side
	local ways, all = {}, {}
	local scene = of.scene(name)
	local world = scene.start(scene.seed)
	return {
		ways = ways,
		all = all,
		step = function(tick: number)
			of.within = 0
			local began = os.clock()
			scene.act(world, tick)
			world:step()
			table.insert(all, (os.clock() - began) * 1000)
			table.insert(ways, of.within)
		end,
		hash = function(): string
			return world:hash()
		end,
		stop = function()
			scene.stop(world)
		end,
	}
end

local function about(list: { number }): string
	local sorted, sum, over = table.clone(list), 0, 0
	table.sort(sorted)
	for _, ms in sorted do
		sum += ms
		over += if ms > 2 then 1 else 0
	end
	return string.format(
		"mean %6.2f, longest %6.1f, the next %6.1f and %6.1f, over 2 ms: %d of %d",
		sum / #sorted,
		sorted[#sorted],
		sorted[#sorted - 1],
		sorted[#sorted - 2],
		over,
		#sorted
	)
end

for _, scene in SCENES do
	local sides: { Side } = {}
	for _, of in codes do
		table.insert(sides, side(of, scene))
		task.wait()
	end
	for tick = 1, TICKS do
		for turn = 0, 1 do
			sides[(tick + turn) % 2 + 1].step(tick)
			task.wait()
		end
	end
	for i, of in codes do
		print(`{scene}, {of.name}: finding ways, ms a tick: {about(sides[i].ways)}`)
		print(`{scene}, {of.name}: a whole tick: {about(sides[i].all)}`)
	end
	print(`{scene}: {if sides[1].hash() == sides[2].hash() then "the same world" else "ANOTHER WORLD"}`)
	for _, played in sides do
		played.stop()
	end
end
