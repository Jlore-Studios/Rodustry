--!strict
-- Rodustry: original file (GPL-3.0).
-- The dialog of a map's filters against data/upstream/vectors/editor-generate.json
-- (tools/extract/VectorsEditorGenerate.java): the scene's whole tree and drawing after every step, the filters, the
-- preview's pixels, and the map that applying them makes.
local fs = require("@lune/fs")
local assert = require("../../assert")
local dialogs = require("../../editordialogs")
local editing = require("../../editing")
local entities = require("../../entities")
local json = require("../../../tools/json")
local scenes = require("../../scenes")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core") :: any
local EditorTile = require("../../../src/core/editor/EditorTile") :: any
local Events = require("../../../src/core/arc/Events") :: any
local ExecutorService = require("../../../src/core/java/ExecutorService")
local GenerateFilter = require("../../../src/core/maps/filters/GenerateFilter") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local JsonIO = require("../../../src/core/io/JsonIO")
local Log = require("../../../src/core/arc/util/Log") :: any
local Long = require("../../../src/core/java/Long")
local MapEditor = require("../../../src/core/editor/MapEditor") :: any
local MapGenerateDialog = require("../../../src/core/editor/MapGenerateDialog")
local Maps = require("../../../src/core/maps/Maps") :: any
local Mathf = require("../../../src/core/arc/math/Mathf") :: any
local MedianFilter = require("../../../src/core/maps/filters/MedianFilter") :: any
local MirrorFilter = require("../../../src/core/maps/filters/MirrorFilter") :: any
local NoiseFilter = require("../../../src/core/maps/filters/NoiseFilter") :: any
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local ScatterFilter = require("../../../src/core/maps/filters/ScatterFilter") :: any
local ScrollPane = require("../../../src/core/arc/scene/ui/ScrollPane")
local Seq = require("../../../src/core/arc/struct/Seq")
local Slider = require("../../../src/core/arc/scene/ui/Slider")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Threads = require("../../../src/core/arc/util/Threads")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/core/core/World") :: any

local vectors = dialogs.shared(json.decode(fs.readFile("data/upstream/vectors/editor-generate.json")))
local tell = dialogs.tell

local W, H = 9, 7

local generate: any

-- A filter that asks for another update while the preview is made, once for each of busy, and may fail then.
local BusyFilter: any = setmetatable({ busy = 0, fails = false, className = "BusyFilter" }, GenerateFilter)
BusyFilter.__index = BusyFilter

function BusyFilter.options(): { any }
	return {}
end

function BusyFilter.applyGenerateInput(_self: any, input: any)
	if BusyFilter.busy > 0 then
		BusyFilter.busy -= 1
		generate:update()
		if BusyFilter.fails then
			error("IllegalStateException: busy", 0)
		end
	end
	if input.x == 0 and input.y == 0 then
		tell("made", Vars.world:isGenerating())
	end
	input.floor = Blocks.grass
end

local function mirror(angle: number, x: number, y: number): any
	local out = MirrorFilter.new()
	out.angle, out.axisX, out.axisY = angle, x, y
	return out
end

local function noise(floor: any, block: any, threshold: number): any
	local out = NoiseFilter.new()
	out.seed = 77
	out.floor, out.block, out.threshold, out.scl = floor, block, Num.f32(threshold), 5
	return out
end

local function filters(n: number): any
	if n == 0 then
		return Seq.new()
	elseif n == 1 then
		return Seq.with(
			noise(Blocks.sand, Blocks.sandWall, 0.5),
			noise(Blocks.grass, Blocks.air, 0.45),
			ScatterFilter.new()
		)
	elseif n == 2 then
		return Seq.with(mirror(45, 0.5, 0.5), mirror(90, 0.25, 0.5))
	elseif n == 3 then
		return Seq.with(mirror(0, 0.5, 0.25))
	elseif n == 4 then
		return Seq.with(noise(Blocks.sand, Blocks.sandWall, 0.5), mirror(135, 0.5, 0.5))
	elseif n == 5 then
		local busy = setmetatable({}, BusyFilter)
		GenerateFilter.construct(busy)
		return Seq.with(busy)
	elseif n == 7 then
		return Seq.with(mirror(0, 1.5, 0.5), mirror(90, 0.5, Num.f32(1.7)))
	elseif n == 8 then
		local median = MedianFilter.new()
		median.radius = 7
		return Seq.with(median)
	end
	local every = Seq.new()
	for _, new in Maps.allFilterTypes do
		local filter = new()
		filter.seed = 100 + every.size
		if not filter:isPost() then
			every:add(filter)
		end
	end
	return every
end

local function world()
	local tiles = Vars.world:resize(W, H)
	for i = 0, W * H - 1 do
		local x, y = i % W, i // W
		local floor = if (x + y) % 3 == 0 then Blocks.darksand elseif x > 5 then Blocks.stone else Blocks.grass
		local wall = if x * y % 5 == 4 then Blocks.stoneWall elseif i == 11 then Blocks.copperWall else Blocks.air
		tiles:set(x, y, EditorTile.new(x, y, floor.id, if x == 3 then Blocks.oreCopper.id else Blocks.air.id, wall.id))
	end
	tiles:get(1, 0).data = 5
	tiles:get(2, 0).extraData = 300
end

-- The dialog, the pixels and the texture that tellAll last saw.
local seen: { any } = {}

local function tellAll()
	local list, dragging, pixmap = generate.filters, generate.draggingField, generate.pixmap
	-- Java's vectors don't have these: what a preview no longer uses is freed, and its texture has its pixels once it's
	-- made.
	if seen[1] == generate and seen[2] ~= nil and seen[2] ~= pixmap then
		assert.truthy(seen[2]:isDisposed())
		assert.truthy(seen[3]:isDisposed())
	end
	seen = { generate, pixmap, generate.texture }
	if pixmap ~= nil and not generate.generating then
		assert.truthy(buffer.tostring(generate.texture.image:getPixels()) == buffer.tostring(pixmap:getPixels()))
	end
	tell(
		if list:isEmpty() or getmetatable(list:first()) ~= BusyFilter then JsonIO.write(list) else "busy",
		generate.generating,
		generate.updateQueued,
		if dragging == nil then -1 else list:indexOf(dragging, true)
	)
	tell(
		`{pixmap == nil}{generate.texture == nil}{generate.preview == nil}{generate.buffer1 == nil}{generate.buffer2 == nil}`
	)
	if pixmap ~= nil then
		for y = 0, pixmap.height - 1 do
			local row = {}
			for x = 0, pixmap.width - 1 do
				table.insert(row, string.format("%x", pixmap:get(x, y) % 0x100000000))
			end
			tell(table.concat(row, ","))
		end
	end
	tell(Vars.world:isGenerating())
end

local function on(x: number, y: number): any
	local preview = generate.preview
	return preview:localToStageCoordinates(Vec2.new(Num.f32(preview:getWidth() * x), Num.f32(preview:getHeight() * y)))
end

-- Plays the case of that name. mobile: whether it's on a phone.
local function play(name: string, applied: boolean, mobile: boolean?)
	entities.content()
	local typed = {
		"",
		"12",
		"[{class:mindustry.maps.filters.NoiseFilter,seed:5,scl:3,threshold:0.4,octaves:2,falloff:0.5,floor:sand,block:sand-wall}]",
		"[abc",
		"abc",
	}
	local renderer, headless, changes, executor = Vars.renderer, Vars.headless, Vars.updateEditorOnChange, Core.executor
	local logger = Log.logger
	local seed0, seed1 = { Mathf.rand:getState(0) }, { Mathf.rand:getState(1) }
	local had: { [any]: any } = {}
	for _, block in Vars.content:blocks() do
		had[block] = { block.mapColor, block.decoration }
	end
	local ok, e = pcall(dialogs.acting, vectors, name, typed, function()
		local ui = Vars.ui
		function ui.showException(_self: any, _e: any)
			tell("exception")
		end
		-- as Java's run is
		Vars.headless = true
		Log.logger = function() end
		Core.executor = ExecutorService.new()
		Vars.world = World.new()
		Vars.maps = setmetatable({}, Maps)
		Vars.editor = MapEditor.new()
		local function nothing() end
		Vars.renderer = {
			blocks = {
				floor = {
					recacheTile = nothing,
					reload = function(_self: any, ignoreWalls: boolean)
						tell("floor", ignoreWalls)
					end,
				},
				reload = function()
					tell("blocks")
				end,
				invalidateTile = nothing,
				addFloorIndex = nothing,
				removeFloorIndex = nothing,
				recacheWall = nothing,
				updateShadowTile = nothing,
			},
		}
		for _, block in Vars.content:blocks() do
			local id = block.id
			block.mapColor = Color.new((id % 256) / 255, (id * 7 % 256) / 255, (id * 31 % 256) / 255, 1)
			if block:isFloor() then
				block.decoration = if id % 11 == 0 then Blocks.boulder else Blocks.air
			end
		end
		Vars.mobile = mobile == true
		world()
		Mathf.rand:setSeed(12345)
		BusyFilter.busy = 0
		generate = MapGenerateDialog.new(applied)
	end, {
		show = function(v)
			if applied then
				generate:show(function(list)
					generate:applyToEditor(list)
				end)
			else
				generate:show(filters(v), function(out)
					tell("applied", out == generate.filters, out.size)
				end)
			end
		end,
		filters = function(v)
			generate.filters:set(filters(v))
			if generate.preview ~= nil then
				generate:rebuildFilters()
				generate:update()
			end
		end,
		busy = function(v)
			BusyFilter.busy = math.abs(v)
			BusyFilter.fails = v < 0
		end,
		px = function(v)
			scenes.pointer.x = Num.toInt(on(Num.f32(v / 100), 0).x)
		end,
		py = function(v)
			scenes.pointer.y = Num.toInt(on(0, Num.f32(v / 100)).y)
		end,
		since = function(v)
			generate.lastDrag = if v > 0 then 0 else 2 ^ 52
		end,
		slide = function(v)
			local slider = dialogs.all(Slider)[v + 1]
			local min, max = slider:getMinValue(), slider:getMaxValue()
			slider:setValue(Num.f32(min + Num.f32(Num.f32(max - min) / 4)))
		end,
		edit = function()
			Vars.editor:tile(0, 0):setFloor(Blocks.sand:asFloor())
			Vars.editor:flushOp()
			tell(Vars.editor:canUndo())
		end,
		changes = function(v)
			Vars.updateEditorOnChange = v > 0
		end,
		focus = function()
			local focus = Core.scene:getScrollFocus()
			tell(
				if focus == nil
					then "null"
					elseif Obj.instanceOf(focus, ScrollPane) then "pane"
					elseif focus == generate then "dialog"
					else "other"
			)
		end,
		focused = function(v)
			Core.scene:setKeyboardFocus(if v == 0 then nil elseif v == 1 then generate else generate.preview)
		end,
		tell = tellAll,
		tiles = function()
			Vars.world.tiles:eachTile(function(tile)
				tell(
					`{tile:blockID()},{tile:floorID()},{tile:overlayID()},{Long.toDecimal(tile:getPackedData())}{if tile.build
							== nil
						then ""
						else "b"}`
				)
			end)
			tell(Vars.editor:canUndo())
		end,
	})
	Groups.clear()
	for block, was in had do
		block.mapColor, block.decoration = was[1], was[2]
	end
	Mathf.rand:setState(seed0[1], seed0[2], seed1[1], seed1[2])
	Vars.renderer, Vars.headless, Vars.updateEditorOnChange, Core.executor = renderer, headless, changes, executor
	Log.logger = logger
	if not ok then
		error(e, 0)
	end
end

-- A dialog without its window, over a small map of stone, and what it posts for the next frame.
local function alone(width: number, height: number, make: () -> any, run: (dialog: any, frame: () -> ()) -> ())
	local remove = Events.collect(function()
		editing.within(function()
			local list = make()
			Vars.editor = MapEditor.new()
			Vars.editor:beginEdit(width, height)
			local posted: { () -> () } = {}
			local app = Core.app
			Core.app = {
				post = function(_self: any, runnable: () -> ())
					table.insert(posted, runnable)
				end,
			}
			local pixmap = Pixmap.new(width, height)
			local dialog = setmetatable({
				filters = list,
				input = GenerateFilter.GenerateInput.new(),
				scaling = 1,
				generating = false,
				updateQueued = false,
				pixmap = pixmap,
				texture = Texture.new(pixmap),
				buffer1 = buffer.create(width * height * 8),
				buffer2 = buffer.create(width * height * 8),
			}, { __index = MapGenerateDialog })
			local ok, e = pcall(run :: any, dialog, function()
				local now = posted
				posted = {}
				for _, runnable in now do
					runnable()
				end
			end)
			Threads.setRest(nil)
			Threads.setBeside(nil)
			Core.app = app
			if not ok then
				error(e, 0)
			end
		end)
	end)
	remove()
end

return {
	["the filters rest at each row of the map as they are applied"] = function()
		alone(20, 30, function()
			return Seq.with(noise(Blocks.sand, Blocks.sandWall, 0.5), ScatterFilter.new(), MedianFilter.new())
		end, function(dialog)
			local list = dialog.filters
			local rests, tiles, most = 0, 0, 0
			for _, filter in list do
				local apply = filter.applyGenerateInput
				function filter.applyGenerateInput(self: any, input: any)
					tiles += 1
					most = math.max(most, tiles)
					apply(self, input)
				end
			end
			Threads.setRest(function()
				rests += 1
				tiles = 0
			end)
			dialog:applyToEditor(list)
			assert.equal(most, 30)
			-- Each filter's columns, and then its rows.
			assert.truthy(rests >= 3 * (20 + 30), tostring(rests))
		end)
	end,
	["a preview is made beside the frames, whose world isn't being made meanwhile"] = function()
		alone(12, 10, function()
			return Seq.with(noise(Blocks.sand, Blocks.air, 0.5))
		end, function(dialog, frame)
			local works: { thread } = {}
			Threads.setBeside(function(run: () -> ())
				table.insert(works, coroutine.create(run))
			end)
			Threads.setRest(function()
				if coroutine.isyieldable() then
					coroutine.yield()
				end
			end)
			local function work(): boolean
				local at = works[#works]
				assert.truthy(coroutine.resume(at))
				assert.equal(Vars.world:isGenerating(), false)
				return coroutine.status(at) ~= "dead"
			end
			dialog:update()
			assert.truthy(dialog.generating)
			assert.equal(#works, 1)
			local steps = 1
			while work() do
				steps += 1
			end
			-- Reading 12 columns, a filter's 10 rows and drawing 12 columns.
			assert.equal(steps, 35)
			assert.truthy(dialog.generating, "until the texture has it")
			frame()
			assert.equal(dialog.generating, false)
			local sand = 0
			for i = 0, 12 * 10 - 1 do
				sand += if buffer.readf64(dialog.buffer1, i * 8) // 0x10000 % 0x10000 == Blocks.sand.id then 1 else 0
			end
			assert.truthy(sand > 0 and sand < 120)

			-- What changes meanwhile has another made after it, once.
			dialog:update()
			work()
			dialog:update()
			dialog:update()
			assert.equal(#works, 2)
			local more = true
			while more do
				more = work()
			end
			frame()
			assert.equal(#works, 3)
			assert.truthy(dialog.generating)

			-- One that nobody will see stops where it is, and tells the world nothing.
			work()
			dialog:giveUp()
			assert.equal(dialog.generating, false)
			Vars.world:setGenerating(true)
			assert.truthy(coroutine.resume(works[3]))
			assert.equal(coroutine.status(works[3]), "dead")
			assert.truthy(Vars.world:isGenerating())
			Vars.world:setGenerating(false)
			frame()
			assert.equal(dialog.generating, false)
		end)
	end,
	["a filter isn't asked about each tile that it leaves as it is"] = function()
		alone(20, 30, function()
			-- As most of a map's first filters: for a floor that isn't there.
			local filter = ScatterFilter.new()
			filter.flooronto, filter.block = Blocks.sand, Blocks.boulder
			return Seq.with(filter)
		end, function(dialog, frame)
			local filter = dialog.filters:first()
			local asked = 0
			function filter.applyGenerateInput(self: any, input: any)
				asked += 1
				ScatterFilter.applyGenerateInput(self, input)
			end
			local sets = 0
			local tile = Vars.editor:tile(3, 3)
			function tile.setPackedData()
				sets += 1
			end
			dialog:applyToEditor(dialog.filters)
			dialog:update()
			frame()
			assert.equal({ asked, sets }, { 0, 0 })
			-- And one that it can change, it is.
			Vars.editor:tile(3, 4):setFloor(Blocks.sand:asFloor())
			filter.chance = 1
			dialog:applyToEditor(dialog.filters)
			assert.equal({ asked, sets }, { 1, 0 })
			assert.equal(Vars.editor:tile(3, 4):block(), Blocks.boulder)
			assert.equal(rawget(Vars.editor:tile(5, 5), "data"), nil, "a tile without data has no room for it")
		end)
	end,
	["what the editor applies is shown, changed, added, copied, loaded and applied as in Java"] = function()
		play("applied", true)
	end,
	["every filter has its card, its preview and its map as in Java"] = function()
		play("every", true)
	end,
	["what a map keeps is reset, added to and handed over as in Java"] = function()
		play("kept", false)
	end,
	["the mouse drags a mirror's line as in Java"] = function()
		play("mirrors", false)
	end,
	["lines past a map, a wide preview and updates at once are as in Java"] = function()
		play("more", false)
	end,
	["updates wait for one another, and the wheel for its pane, as in Java"] = function()
		play("busy", true)
	end,
	["a phone's preview is as in Java"] = function()
		play("mobile", true, true)
	end,
	["a drag updates the preview once 33 ms are over"] = function()
		local updates = 0
		local dialog = { lastDrag = 1000 }
		function dialog.update()
			updates += 1
		end
		local millis = Time.millis()
		for _, case in { { 1032, 0 }, { 1033, 1 }, { 1034, 1 }, { 1066, 2 } } do
			Time.setMillis(case[1])
			MapGenerateDialog.dragUpdate(dialog, false)
			assert.equal(updates, case[2])
		end
		Time.setMillis(millis)
	end,
}
