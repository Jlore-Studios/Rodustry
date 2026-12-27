--!strict
-- Rodustry: original file (GPL-3.0).
-- Which chunks of the floor are baked, when, and where their images lie (roblox/client/render/Floors), with bakers that
-- note what they are told. FloorBaker's own spec is PartBackend.spec's.
local assert = require("../assert")
local Floors = require("../../roblox/client/render/Floors")

local WALLS = { id = 2 }
local LAYERS = { { id = 0 }, { id = 1 }, WALLS }

local function newBaker(): any
	local baker: any = { lists = {}, levels = {}, sharp = {}, baked = 0, dropped = 0, ok = true, lost = false }
	local function key(chunk: any): string
		return `{chunk.x} {chunk.y}`
	end
	function baker.bake(_self: any, chunk: any, lists: { any }, pause: (() -> ())?, sharp: number?): (boolean, boolean)
		if pause ~= nil then
			pause()
		end
		baker.baked += 1
		if baker.fails then
			error("broken")
		end
		if baker.ok then
			baker.lists[key(chunk)] = table.clone(lists)
			baker.sharp[key(chunk)] = sharp
		end
		return baker.ok, baker.lost
	end
	function baker.place(_self: any, chunk: any, level: number)
		baker.levels[key(chunk)] = level
	end
	function baker.drop(_self: any, chunk: any)
		baker.dropped += 1
		baker.lists[key(chunk)] = nil
	end
	function baker.rest(_self: any)
		baker.rested = (baker.rested or 0) + 1
	end
	return baker
end

-- A chunk as FloorRenderer caches it: a step for each layer that has something.
local function newChunk(x: number, y: number, names: { [number]: string }): { any }
	local chunk: { any } = { false, false, false }
	for i, name in names do
		chunk[i] = { name = "list", list = name, chunk = chunk, x = x, y = y, layer = LAYERS[i] }
	end
	return chunk
end

local function setup(pause: (() -> ())?): (any, any, any, { number })
	local ground, walls = newBaker(), newBaker()
	local size = { 60, 60 }
	local floors = Floors.new(ground, walls, {
		walls = WALLS,
		size = function(): (number, number)
			return size[1], size[2]
		end,
		limit = 2,
		pause = pause,
	})
	return floors, ground, walls, size
end

-- A frame that sees chunks, each layer of them at 10 times its number, in chunks from x to x2 across the first row.
local function see(floors: any, chunks: { { any } }, x: number, x2: number): boolean
	local all = true
	for i = 1, 3 do
		for _, chunk in chunks do
			if chunk[i] then
				all = floors:see(chunk[i], i * 10) and all
			end
		end
	end
	floors:finish(x * 240 + 1, 1, x2 * 240 + 230, 200)
	return all
end

return {
	["a chunk is baked once for all of its layers, its walls apart, and again when one is another"] = function()
		local floors, ground, walls = setup()
		local chunk = newChunk(0, 0, { "sand", "water", "rock" })
		assert.equal(see(floors, { chunk }, 0, 0), true)
		assert.equal(ground.lists["0 0"], { "sand", "water" })
		assert.equal(walls.lists["0 0"], { "rock" })
		assert.equal(ground.levels["0 0"], 10)
		assert.equal(walls.levels["0 0"], 30)
		see(floors, { chunk }, 0, 0)
		see(floors, { chunk }, 0, 0)
		assert.equal(ground.baked, 1)
		-- FloorRenderer makes a layer anew, in the same table, and takes the walls away.
		chunk[2] = { name = "list", list = "ice", chunk = chunk, x = 0, y = 0, layer = LAYERS[2] }
		chunk[3] = false
		see(floors, { chunk }, 0, 0)
		assert.equal(ground.lists["0 0"], { "sand", "ice" })
		assert.equal(walls.lists["0 0"], nil)
		assert.equal(ground.baked, 2)
		see(floors, { chunk }, 0, 0)
		assert.equal(ground.baked, 2)
	end,

	["one chunk a frame, and those off the screen go when there are too many"] = function()
		local floors, ground = setup()
		local size = { 120, 30 }
		floors.options.size = function(): (number, number)
			return size[1], size[2]
		end
		local chunks = {}
		for x = 0, 3 do
			chunks[x + 1] = newChunk(x, 0, { `floor {x}` })
		end
		see(floors, { chunks[1], chunks[2] }, 0, 1)
		assert.equal(ground.baked, 1)
		see(floors, { chunks[1], chunks[2] }, 0, 1)
		assert.equal(ground.baked, 2)
		for _ = 1, 3 do
			see(floors, { chunks[3], chunks[4] }, 2, 3)
		end
		assert.equal(ground.lists, { ["2 0"] = { "floor 2" }, ["3 0"] = { "floor 3" } })
		-- Back at the first, which has to be baked again.
		see(floors, { chunks[1] }, 0, 0)
		assert.equal(ground.lists["0 0"], { "floor 0" })
		-- Another map.
		size[1] = 90
		floors:finish(0, 0, 1, 1)
		assert.equal(ground.lists, {})
		see(floors, { chunks[1] }, 0, 0)
		assert.equal(ground.lists, { ["0 0"] = { "floor 0" } })
		floors:forget()
		assert.equal(ground.lists, {})
		see(floors, { chunks[1] }, 0, 0)
		assert.equal(ground.lists, { ["0 0"] = { "floor 0" } })
	end,

	["where the camera jumped to, all that it sees is baked in one frame, and in a flight one chunk a frame"] = function()
		local floors, ground = setup()
		floors.options.jump, floors.options.limit = 10, 9
		floors.options.size = function(): (number, number)
			return 180, 30
		end
		local chunks = {}
		for x = 0, 5 do
			chunks[x + 1] = newChunk(x, 0, { `floor {x}` })
		end
		see(floors, { chunks[1], chunks[2], chunks[3] }, 0, 2)
		assert.equal(ground.baked, 3)
		-- Two come into view at the edge, and the middle is there: no jump.
		see(floors, { chunks[2], chunks[3], chunks[4], chunks[5] }, 1, 4)
		assert.equal(ground.baked, 4)
		see(floors, { chunks[2], chunks[3], chunks[4], chunks[5] }, 1, 4)
		assert.equal(ground.baked, 5)
		-- One that is only out of date is no reason to hurry.
		for x = 1, 3 do
			chunks[x] = newChunk(x - 1, 0, { `other {x}` })
		end
		see(floors, { chunks[1], chunks[2], chunks[3] }, 0, 2)
		assert.equal(ground.baked, 6)
	end,

	["what the last frame didn't show is hidden, and back as it is seen again"] = function()
		local floors, ground, walls = setup()
		local first, second =
			newChunk(0, 0, { [1] = "sand", [3] = "rock" }), newChunk(1, 0, { [1] = "ice", [3] = "wall" })
		see(floors, { first, second }, 0, 1)
		see(floors, { first, second }, 0, 1)
		floors:see(first[1], 10)
		floors:hide()
		assert.equal({ ground.levels["0 0"], walls.levels["0 0"] }, { 10, 30 })
		assert.truthy(ground.levels["1 0"] < -10000 and walls.levels["1 0"] < -10000)
		-- Nothing is seen as ever.
		floors:hide()
		assert.truthy(ground.levels["0 0"] < -10000)
		see(floors, { first, second }, 0, 1)
		assert.equal({ ground.levels["0 0"], ground.levels["1 0"], walls.levels["1 0"] }, { 10, 10, 30 })
		assert.equal(ground.baked, 2)
	end,

	["without the time for all, a jump goes on in the next frames, beside what is on the way"] = function()
		local waiting: { thread } = {}
		local floors, ground = setup(function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end)
		-- No time at all: one chunk begins in each frame.
		floors.options.jump = -1
		floors.options.size = function(): (number, number)
			return 90, 30
		end
		local chunks = {}
		for x = 0, 2 do
			chunks[x + 1] = newChunk(x, 0, { `floor {x}` })
		end
		for i = 1, 3 do
			see(floors, chunks, 0, 2)
			assert.equal({ #waiting, ground.baked, floors.busy }, { i, 0, true })
		end
		see(floors, chunks, 0, 2)
		assert.equal(#waiting, 3)
		for i, thread in waiting do
			assert.truthy(coroutine.resume(thread))
			assert.equal({ ground.baked, floors.busy }, { i, i < 3 })
		end
	end,

	["from far above the images are smaller, so that there is room for all that is seen"] = function()
		local floors, ground = setup()
		floors.options.size = function(): (number, number)
			return 240, 30
		end
		local chunks = {}
		for x = 0, 7 do
			chunks[x + 1] = newChunk(x, 0, { "sand" })
		end
		-- pixels: how many of the screen's go to a unit.
		local function look(x: number, x2: number, pixels: number, frames: number)
			for _ = 1, frames do
				for n = x, x2 do
					floors:see(chunks[n + 1][1], 10)
				end
				floors:finish(x * 240 + 1, 1, x2 * 240 + 230, 200, pixels)
			end
		end
		-- Two are what there is room for: they have four pixels to a unit.
		look(0, 0, 0.5, 2)
		assert.equal(ground.sharp, { ["0 0"] = 4 })
		-- All eight would take four times the room. With half the pixels there is room for eight.
		look(0, 7, 0.5, 20)
		assert.equal(ground.lists["7 0"], { "sand" })
		assert.equal(ground.dropped, 0)
		for x = 0, 7 do
			assert.truthy(ground.sharp[`{x} 0`] < 4, `chunk {x}`)
		end
		assert.truthy(floors.grid.weight <= 2, `{floors.grid.weight} for eight`)
		-- One that stays has no more to do.
		local baked = ground.baked
		look(0, 7, 0.5, 20)
		assert.equal(ground.baked, baked)
		-- Near again, it is sharp again, and beside it there is room for four of the others, for when the camera goes up.
		look(2, 2, 4, 3)
		assert.equal(ground.sharp["2 0"], 4)
		assert.equal(ground.baked, baked + 1)
		assert.equal(ground.dropped, 3)
		assert.equal(floors.grid.weight, 2)
		-- A screen that shows two pixels to a unit has them, however much of the map it sees.
		look(0, 7, 2, 30)
		for x = 0, 7 do
			assert.truthy(ground.sharp[`{x} 0`] >= 2, `chunk {x}`)
		end
	end,

	["without memory for another sharpness a chunk keeps its image, and goes only when it shows what isn't there"] = function()
		local floors, ground, walls = setup()
		local chunk = newChunk(0, 0, { [1] = "sand", [3] = "rock" })
		-- Whether the chunk is shown by images.
		local function look(sharp: number, frames: number): boolean
			local all = true
			for _ = 1, frames do
				all = floors:see(chunk[1], 10, sharp) and floors:see(chunk[3], 30, sharp)
				floors:finish(1, 1, 230, 200)
			end
			return all
		end
		look(4, 2)
		assert.equal({ ground.sharp["0 0"], walls.sharp["0 0"] }, { 4, 4 })
		ground.ok = false
		local baked = ground.baked
		assert.equal(look(2, 100), true)
		assert.equal({ ground.lists["0 0"], walls.lists["0 0"] }, { { "sand" }, { "rock" } })
		assert.equal({ ground.dropped, walls.dropped }, { 0, 0 })
		assert.equal({ ground.baked, ground.sharp["0 0"] }, { baked + 1, 4 })
		-- It is tried again, and comes once there is memory. The walls may have none by themselves.
		ground.ok, walls.ok = true, false
		assert.equal(look(2, 300), true)
		assert.equal({ ground.sharp["0 0"], walls.sharp["0 0"] }, { 2, 4 })
		walls.ok = true
		look(2, 302)
		assert.equal({ ground.sharp["0 0"], walls.sharp["0 0"] }, { 2, 2 })
		-- The floor is another now: its old image is wrong.
		ground.ok = false
		chunk[1] = { name = "list", list = "ice", chunk = chunk, x = 0, y = 0, layer = LAYERS[1] }
		assert.equal(look(2, 3), false)
		assert.equal({ ground.lists, walls.lists }, { {}, {} } :: any)
		ground.ok = true
		assert.equal(look(2, 303), true)
		assert.equal({ ground.lists["0 0"], walls.lists["0 0"] }, { { "ice" }, { "rock" } })
	end,

	["a chunk that isn't drawn yet takes no other's turn"] = function()
		local floors, ground = setup()
		floors.options.size = function(): (number, number)
			return 120, 30
		end
		local chunks = {}
		for x = 0, 3 do
			chunks[x + 1] = newChunk(x, 0, { "sand" })
		end
		-- The renderer has cached the first two so far, which are furthest from the middle of what is seen.
		for frame = 1, 2 do
			floors:see(chunks[1][1], 10)
			floors:see(chunks[2][1], 10)
			floors:finish(1, 1, 4 * 240 + 230, 200)
			assert.equal(ground.baked, frame)
		end
	end,

	["a layer with nothing on it has no image"] = function()
		local floors, ground, walls = setup()
		local chunk = newChunk(0, 0, { [1] = "sand", [2] = "water", [3] = "rock" })
		chunk[2].list, chunk[3].list = { count = 0 }, { count = 0 }
		assert.equal(see(floors, { chunk }, 0, 0), true)
		assert.equal({ ground.lists["0 0"], walls.baked }, { { "sand" }, 0 })
		assert.equal(see(floors, { chunk }, 0, 0), true)
		assert.equal(ground.baked, 1)
		-- What was there goes.
		chunk[1] = { name = "list", list = { count = 0 }, chunk = chunk, x = 0, y = 0, layer = LAYERS[1] }
		assert.equal(see(floors, { chunk }, 0, 0), true)
		assert.equal({ ground.lists, ground.baked }, { {} :: any, 1 })
	end,

	["one that changes while it is baked in a jump is baked again after that, not beside it"] = function()
		local waiting: { thread } = {}
		local floors, ground = setup(function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end)
		floors.options.jump = -1
		floors.options.size = function(): (number, number)
			return 90, 30
		end
		local chunks = { newChunk(0, 0, { "floor 0" }), newChunk(1, 0, { "floor 1" }), newChunk(2, 0, { "floor 2" }) }
		-- The middle one begins, and is another while the others do.
		see(floors, chunks, 0, 2)
		chunks[2] = newChunk(1, 0, { "other 1" })
		for _ = 1, 5 do
			see(floors, chunks, 0, 2)
		end
		assert.equal(#waiting, 3)
		for _, thread in table.clone(waiting) do
			assert.truthy(coroutine.resume(thread))
		end
		assert.equal(ground.lists["1 0"], { "floor 1" })
		see(floors, chunks, 0, 2)
		assert.equal(#waiting, 4)
		assert.truthy(coroutine.resume(waiting[4]))
		assert.equal(ground.lists, { ["0 0"] = { "floor 0" }, ["1 0"] = { "other 1" }, ["2 0"] = { "floor 2" } })
	end,

	["a chunk that can't be baked is shown as sprites, until it is another"] = function()
		local floors, ground, walls = setup()
		local chunk = newChunk(0, 0, { [1] = "sand", [3] = "rock" })
		walls.lost = true
		assert.equal(see(floors, { chunk }, 0, 0), true)
		assert.equal(see(floors, { chunk }, 0, 0), false)
		assert.equal(ground.lists, {})
		assert.equal(walls.lists, {})
		assert.equal(ground.baked, 1)
		walls.lost = false
		chunk[1] = { name = "list", list = "grass", chunk = chunk, x = 0, y = 0, layer = LAYERS[1] }
		see(floors, { chunk }, 0, 0)
		assert.equal(see(floors, { chunk }, 0, 0), true)
		assert.equal(ground.lists["0 0"], { "grass" })
		-- No memory for it.
		ground.ok = false
		chunk[1] = { name = "list", list = "snow", chunk = chunk, x = 0, y = 0, layer = LAYERS[1] }
		see(floors, { chunk }, 0, 0)
		assert.equal(see(floors, { chunk }, 0, 0), false)
		-- An error isn't kept quiet, and doesn't stop the others.
		ground.fails = true
		chunk[1] = { name = "list", list = "mud", chunk = chunk, x = 0, y = 0, layer = LAYERS[1] }
		assert.errors(function()
			see(floors, { chunk }, 0, 0)
		end, "broken")
		ground.fails, ground.ok = false, true
		assert.equal(see(floors, { chunk }, 0, 0), false)
		local other = newChunk(1, 0, { "sand" })
		see(floors, { other }, 1, 1)
		assert.equal(ground.lists["1 0"], { "sand" })
	end,

	["a chunk there was no memory for is tried again after a while"] = function()
		local floors, ground = setup()
		local chunk = newChunk(0, 0, { [1] = "sand" })
		ground.ok = false
		see(floors, { chunk }, 0, 0)
		assert.equal(ground.baked, 1)
		for _ = 1, 299 do
			assert.equal(see(floors, { chunk }, 0, 0), false)
		end
		assert.equal(ground.baked, 1)
		see(floors, { chunk }, 0, 0)
		see(floors, { chunk }, 0, 0)
		assert.equal(ground.baked, 2)
		ground.ok = true
		for _ = 1, 302 do
			see(floors, { chunk }, 0, 0)
		end
		assert.equal({ ground.baked, see(floors, { chunk }, 0, 0) }, { 3, true })
		assert.equal(ground.lists["0 0"], { "sand" })
		-- One whose image can't be read isn't: that doesn't change by itself.
		ground.lost = true
		local other = newChunk(1, 0, { [1] = "ice" })
		for _ = 1, 700 do
			see(floors, { other }, 1, 1)
		end
		assert.equal(ground.baked, 4)
	end,

	["an image lies as low as the lowest of its layers, and one with only walls has no floor"] = function()
		local floors, ground, walls = setup()
		local chunk, only = newChunk(1, 0, { "sand", "water" }), newChunk(0, 1, { [3] = "rock" })
		for frame = 1, 3 do
			floors:see(chunk[1], 3 + frame)
			floors:see(chunk[2], 8 + frame)
			floors:see(only[3], 20 + frame)
			floors:finish(1, 1, 470, 470)
			assert.equal(ground.levels["1 0"], 3 + frame)
			assert.equal(walls.levels["0 1"], 20 + frame)
		end
		assert.equal(ground.lists, { ["1 0"] = { "sand", "water" } })
		assert.equal(walls.lists, { ["0 1"] = { "rock" } })
		assert.equal(ground.baked, 1)
	end,

	["all chunks of the floor lie at one level, one without the lowest layer too"] = function()
		local floors, ground, walls = setup()
		local both, upper = newChunk(0, 0, { "sand", "water", "rock" }), newChunk(1, 0, { [2] = "water", [3] = "rock" })
		for _ = 1, 3 do
			see(floors, { upper, both }, 0, 1)
			assert.equal(ground.levels, { ["0 0"] = 10, ["1 0"] = 10 })
			assert.equal(walls.levels, { ["0 0"] = 30, ["1 0"] = 30 })
		end
		-- Where no chunk that is seen has that layer, the next one is the lowest.
		see(floors, { upper }, 1, 1)
		assert.equal(ground.levels["1 0"], 20)
		see(floors, { upper, both }, 0, 1)
		assert.equal(ground.levels, { ["0 0"] = 10, ["1 0"] = 10 })
	end,

	["a bake can take frames, and a map that goes meanwhile takes its image along"] = function()
		local waiting: thread? = nil
		local floors, ground, _, size = setup(function()
			waiting = coroutine.running()
			coroutine.yield()
		end)
		local a, b = newChunk(0, 0, { "a" }), newChunk(1, 0, { "b" })
		see(floors, { a, b }, 0, 1)
		see(floors, { a, b }, 0, 1)
		assert.equal(ground.baked, 0)
		coroutine.resume(waiting :: thread)
		assert.equal(ground.baked, 1)
		see(floors, { a, b }, 0, 1)
		size[1] = 90
		see(floors, { a, b }, 0, 1)
		coroutine.resume(waiting :: thread)
		assert.equal(ground.baked, 2)
		assert.equal(ground.lists, {})
	end,
}
