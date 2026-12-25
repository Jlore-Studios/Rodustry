--!strict
-- Rodustry: original file (GPL-3.0).
-- Lists that are kept on the screen as images (roblox/client/render/Sheets), with an AssetService whose images hold their
-- pixels and count their megabytes: the map editor's buildings, and the main menu.
local assert = require("../assert")
local drawn = require("../drawn")
local host = require("./host")
local keep = require("../keep")
local newBackend = require("./backend")
local pixels = require("./pixels")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local DrawList = require("../../src/view/DrawList") :: any
local Mat = require("../../src/core/arc/math/Mat") :: any
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")

-- As the Charts' spec has it: an image for "wide", and "half", which can't be read.
local function setup(pause: (() -> ())?): any
	drawn.setup()
	local world = host.new()
	-- The time only a test moves: on a busy machine an image can take longer than a frame may, and the next one comes later.
	local clock = { now = 0 }
	world.os = {
		clock = function(): number
			return clock.now
		end,
	}
	local service = pixels.service()
	world.services.AssetService = service
	service.stays = false
	service.locked["rbxassetid://9"] = true
	local assets = world.load("roblox/client/render/Assets").new()
	assets:add({
		[Core.atlas:find("wide").texture.name] = { image = "rbxassetid://7", width = 64, height = 64 },
	})
	local sources = world.load("roblox/client/render/Sources").new(assets)
	local room = world.load("roblox/client/render/Prints").room()
	local sheets = world.load("roblox/client/render/Sheets").new(assets, sources, pause, room)
	return {
		world = world,
		clock = clock,
		service = service,
		assets = assets,
		sources = sources,
		sheets = sheets,
		room = room,
	}
end

-- A step of sprites of 8 by 8 with their middles at the spots, each in its color, if it has one.
local function newStep(name: string, area: { number }, spots: { any }, region: string?): any
	local list = DrawList.new()
	list:begin()
	for _, spot in spots do
		list.colorPacked = (spot[3] or Color.white):toFloatBits()
		list:draw(Core.atlas:find(region or "wide"), spot[1] - 4, spot[2] - 4, 4, 4, 8, 8, 0)
	end
	list:finish()
	return { name = "list", list = list, sheet = name, area = area, disposed = false }
end

local function zoom(by: number, x: number?, y: number?): { number }
	return { by, 0, 0, 0, by, 0, x or 0, y or 0, 1 }
end

-- Where a picture has images on it, and at what turn.
local function on(picture: any): { string }
	local out = {}
	for _, draw in picture.image.drawn do
		if draw[1] == "image" then
			table.insert(out, `{draw[2].X} {draw[2].Y}`)
		end
	end
	return out
end

local BOX = { 0, 0, 10000, 10000 }

-- The pictures a step shows, each as its middle and size, and the pictures themselves.
local function see(set: any, step: any, transform: { number }, box: { number }?): ({ string }, { any })
	local seen, placed = set.sheets:see(step, transform, box or BOX)
	assert.equal(seen, true)
	local where, pictures = {}, {}
	for at = 1, #placed, 5 do
		table.insert(pictures, placed[at])
		table.insert(where, `{placed[at + 1]} {placed[at + 2]} {placed[at + 3]} {placed[at + 4]}`)
	end
	set.sheets:finish()
	return where, pictures
end

local tests = {
	["a list is an image for each cell of its area, and one over an edge is on both"] = function()
		local set = setup()
		-- Two cells across and two down, from (0, 480). None is in the last.
		local step = newStep("a", { 0, 0, 480, 480 }, { { 100, 400 }, { 240, 300 }, { 20, 20 } })
		assert.equal((see(set, step, zoom(2, 10, 20))), {})
		local where, pictures = see(set, step, zoom(2, 10, 20))
		assert.equal(where, { "250 740 480 480", "730 740 480 480", "250 260 480 480" })
		assert.equal(on(pictures[1]), { "200 160", "480 360" })
		assert.equal(on(pictures[2]), { "0 360" })
		assert.equal(on(pictures[3]), { "40 440" })
		assert.equal(pictures[1].Size.X, 480)
		-- They stay as they are.
		local made = set.service.made
		for _ = 1, 5 do
			local _, again = see(set, step, zoom(2, 10, 20))
			assert.equal(again[1], pictures[1])
		end
		assert.equal(set.service.made, made)
	end,

	["a packed list, as the editor's buildings are, is the same"] = function()
		local set = setup()
		local step = newStep("a", { 0, 0, 480, 480 }, { { 100, 400 }, { 240, 300 }, { 20, 20 } })
		step.list = step.list:pack(step.list:newStamps())
		assert.truthy(step.list.packed ~= nil)
		see(set, step, zoom(2, 10, 20))
		local where, pictures = see(set, step, zoom(2, 10, 20))
		assert.equal(where, { "250 740 480 480", "730 740 480 480", "250 260 480 480" })
		assert.equal(on(pictures[1]), { "200 160", "480 360" })
	end,

	["only cells in the view are made, the nearest to its middle first, and few stay that aren't"] = function()
		local waiting: thread? = nil
		local set = setup(function()
			waiting = coroutine.running()
			coroutine.yield()
		end)
		-- At first each image takes longer than a frame may.
		local create = set.service.CreateEditableImage
		set.service.CreateEditableImage = function(self: any, options: any): any
			set.clock.now += 0.011
			return create(self, options)
		end
		local spots = {}
		for x = 0, 59 do
			table.insert(spots, { x * 240 + 100, 100 })
		end
		local step = newStep("a", { 0, 0, 14400, 240 }, spots)
		local function frame(from: number): { string }
			local where = see(set, step, zoom(1, -from * 240), { 0, 0, 1200, 240 })
			local thread = waiting
			if thread ~= nil then
				waiting = nil
				assert.truthy(coroutine.resume(thread))
			end
			return where
		end
		local first
		for _ = 1, 20 do
			first = frame(0)
			if #first > 0 then
				break
			end
		end
		assert.equal(first, { "600 120 240 240" })
		set.service.CreateEditableImage = create
		for from = 0, 55, 5 do
			for _ = 1, 40 do
				frame(from)
			end
			assert.equal(#frame(from), 5)
		end
		local count = 0
		for image in set.service.images do
			count += if image.Size.X == 240 then 1 else 0
		end
		assert.equal(count, 24)
	end,

	["what was there stays until all that is seen of the next is made"] = function()
		local set = setup()
		local area = { 0, 0, 480, 240 }
		local first = newStep("a", area, { { 100, 100 }, { 300, 100 } })
		see(set, first, zoom(1))
		local _, before = see(set, first, zoom(1))
		assert.equal(#before, 2)
		local second = newStep("a", area, { { 50, 100 }, { 350, 100 } })
		local _, during = see(set, second, zoom(1))
		assert.equal({ during[1] == before[1], during[2] == before[2] }, { true, true })
		local _, after = see(set, second, zoom(1))
		assert.equal({ on(after[1]), on(after[2]) }, { { "50 140" }, { "110 140" } })
		-- The same when it is to be sharper.
		local _, blunt = see(set, second, zoom(2))
		assert.equal(blunt[1].Size.X, 240)
		local _, sharp = see(set, second, zoom(2))
		assert.equal(sharp[1].Size.X, 480)
		see(set, second, zoom(2))
		local left = 0
		for image in set.service.images do
			left += if image.Size.X >= 240 then 1 else 0
		end
		assert.equal(left, 2)
		-- And after it was out of sight for a while nothing is left.
		for _ = 1, 122 do
			set.sheets:finish()
		end
		for image in set.service.images do
			assert.truthy(image.Size.X < 240)
		end
	end,

	["a stroke that changes the step each frame shows on the way"] = function()
		local set = setup()
		local shown = {}
		for i = 1, 6 do
			local _, pictures = see(set, newStep("a", { 0, 0, 240, 240 }, { { i * 10, 100 } }), zoom(1))
			table.insert(shown, if pictures[1] ~= nil then on(pictures[1])[1] else "")
		end
		assert.equal(shown, { "", "10 140", "20 140", "30 140", "40 140", "50 140" })
	end,

	["a team's color is on its border"] = function()
		local set = setup()
		local read = set.service.CreateEditableImageAsync
		set.service.CreateEditableImageAsync = function(self: any, content: any): any
			local image = read(self, content)
			buffer.fill(image.data, 0, 200)
			return image
		end
		local area = { 0, 0, 240, 240 }
		local orange = Color.new(1, 0.5, 0, 1)
		local step = newStep("a", area, { { 20, 20 }, { 40, 20, orange }, { 60, 20, orange } } :: { any })
		see(set, step, zoom(1))
		local _, pictures = see(set, step, zoom(1))
		local sources = {}
		for _, draw in pictures[1].image.drawn do
			if draw[1] == "image" then
				table.insert(sources, draw[5])
			end
		end
		assert.equal({ pixels.at(sources[1], 0, 0) }, { 200, 200, 200, 200 })
		local red, green, blue, alpha = pixels.at(sources[2], 0, 0)
		assert.equal({ red, blue, alpha }, { 200, 0, 200 })
		assert.near(green, 100, 1)
		assert.equal(sources[2], sources[3])
	end,

	["what images can't show is left to its sprites"] = function()
		local set = setup()
		local area = { 0, 0, 240, 240 }
		local step = newStep("a", area, { { 100, 100 } })
		assert.equal((set.sheets:see(step, { 0, 1, 0, -1, 0, 0, 0, 0, 1 }, BOX)), false)
		assert.equal((set.sheets:see(step, { 1, 0, 0, 0, -1, 0, 0, 0, 1 }, BOX)), false)
		-- One color, which no page has an image of.
		local white = newStep("b", area, { { 100, 100 } }, "white")
		see(set, white, zoom(1))
		assert.equal((set.sheets:see(white, zoom(1), BOX)), false)
		-- With no memory, until some time has gone by.
		set.service.memory = 0
		see(set, step, zoom(1))
		assert.equal((set.sheets:see(step, zoom(1), BOX)), false)
		set.service.memory = nil
		for _ = 1, 300 do
			set.sheets:see(step, zoom(1), BOX)
			set.sheets:finish()
		end
		assert.equal(#(see(set, step, zoom(1))), 1)
		-- New assets: what couldn't be read may be there.
		set.assets:add({ other = { image = "rbxassetid://8", width = 8, height = 8 } })
		set.sheets:finish()
		assert.equal((set.sheets:see(white, zoom(1), BOX)), true)
	end,

	["one that there was no memory for keeps its sprites while it is tried again, until all that is seen of it is made"] = function()
		local waiting: { thread } = {}
		local set = setup(function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end)
		-- Three cells, each of which takes some frames.
		local step = newStep("a", { 0, 0, 720, 240 }, { { 100, 100 }, { 340, 100 }, { 580, 100 } })
		set.clock.step = 1
		-- Whether its sprites show in a frame, and how many images do.
		local function frame(): (boolean, number)
			local seen, placed = set.sheets:see(step, zoom(1), BOX)
			local images = #placed / 5
			set.sheets:finish()
			local now = waiting
			waiting = {}
			for _, thread in now do
				assert.truthy(coroutine.resume(thread))
			end
			return not seen, images
		end
		set.service.memory = 0
		local shows, tries = false, 0
		while not shows and tries < 100 do
			tries += 1
			shows = frame()
		end
		assert.equal(shows, true)
		-- It is tried again without any, and then with enough.
		for i = 1, 900 do
			if i == 450 then
				set.service.memory = nil
			end
			local sprites, images = frame()
			assert.truthy(sprites or images == 3, `frame {i}: no sprites, and {images} images of 3`)
			shows = sprites
		end
		assert.equal(shows, false)
	end,

	["the menu's thousands of tiles are few images, which take 20 of a client's 80 MB at most"] = function()
		local waiting: { thread } = {}
		local function wait()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end
		local set = setup(wait)
		set.world.task.wait, set.service.slow, set.service.stays = wait, wait, true
		local list = Core.batch
		local spots = {}
		for x = 0, 99 do
			for y = 0, 49 do
				table.insert(spots, { x * 8, y * 8 })
			end
		end
		local step = newStep("menu floor", { -8, -8, 800, 400 }, spots)
		local backend = newBackend()
		local sprites = SpriteFrame.new(backend, { sheets = set.sheets })
		local most = 0
		for _ = 1, 80 do
			list:begin()
			list:setTransform(Mat.new():set(zoom(4)))
			list:call(step)
			list:finish()
			sprites:show(list, 0, 0, 3200, 1600)
			set.sheets:finish()
			most = math.max(most, set.service.used())
			local now = waiting
			waiting = {}
			for _, thread in now do
				assert.truthy(coroutine.resume(thread))
			end
		end
		-- 808 units by 408, in cells of 240.
		assert.equal(#backend.visible(), 8)
		-- The source that was read is there too.
		assert.truthy(most < 20.1, `{most} MB`)
		assert.truthy(set.service.used() < 0.1, `{set.service.used()} MB`)
	end,
}

return keep({ Core }, tests)
