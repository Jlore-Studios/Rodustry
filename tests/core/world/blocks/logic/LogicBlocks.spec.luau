--!strict
-- Rodustry: original file (GPL-3.0).
-- The logic blocks (src/core/world/blocks/logic: LogicBlock, MemoryBlock,
-- MessageBlock, SwitchBlock, LogicDisplay, TileableLogicDisplay and
-- CanvasBlock): their defaults, the accessibility rules and what can
-- break them, the live configs, the canvas palette and its packed
-- pixels, the display commands, the processor's link names and code
-- compression, each setStats override held to Java's blockstats vectors
-- (stats.json), and every logic block in a content build held to Java's
-- initialized content dump through the content check's compare
-- (tools/content/parity.luau), which "block" pending whole would
-- otherwise skip.

local Block = require("../../../../../src/core/world/Block")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local CanvasBlock = require("../../../../../src/core/world/blocks/logic/CanvasBlock")
local ContentData = require("../../../../../src/core/content/ContentData")
local Env = require("../../../../../src/core/world/meta/Env")
local EventType = require("../../../../../src/core/game/EventType")
local Events = require("../../../../../src/core/arc/Events")
local LAccess = require("../../../../../src/core/logic/LAccess")
local LogicBlock = require("../../../../../src/core/world/blocks/logic/LogicBlock")
local LogicDisplay = require("../../../../../src/core/world/blocks/logic/LogicDisplay")
local MemoryBlock = require("../../../../../src/core/world/blocks/logic/MemoryBlock")
local MessageBlock = require("../../../../../src/core/world/blocks/logic/MessageBlock")
local Num = require("../../../../../src/core/java/Num")
local Pal = require("../../../../../src/core/graphics/Pal")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local SwitchBlock = require("../../../../../src/core/world/blocks/logic/SwitchBlock")
local TileableLogicDisplay = require("../../../../../src/core/world/blocks/logic/TileableLogicDisplay")
local Vars = require("../../../../../src/core/Vars")
local assert = require("../../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")
local statshape = require("../../../../statshape")

local f32 = Num.f32
local int32 = Num.int32

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function initializedBlock(name: string): { [string]: any }
	for _, entry in lib.decode(fs.readFile("data/upstream/content/initialized/block.json")).entries do
		if entry.name == name then
			return entry
		end
	end
	error(`no block {name} in the initialized dump`, 2)
end

-- A privileged block's accessibility under each rule, on classes whose rule has no playtesting term.
local function accessibleCases(block: any)
	assert.equal(block:accessible(), true, "an unprivileged block is always accessible")
	block.privileged = true
	assert.equal(block:accessible(), false, "a privileged one is not, in a plain game")
	assert.equal(block:canBreak(nil), false, "and cannot be broken")
	Vars.state.rules.editor = true
	assert.equal(block:accessible(), true, "but the editor may edit it")
	Vars.state.rules.editor = false
	Vars.state.rules.allowEditWorldProcessors = true
	assert.equal(block:accessible(), true, "and so may a game that allows it")
	assert.equal(block:canBreak(nil), true)
	Vars.state.rules.allowEditWorldProcessors = false
	block.privileged = false
end

return {
	["SwitchBlock has upstream's defaults, config and accessibility"] = function()
		build()
		local switch = SwitchBlock.new("switchish")
		assert.truthy(SwitchBlock.instanceOf(switch))
		assert.truthy(Block.instanceOf(switch))
		assert.equal(switch.clickSound, nil)
		assert.equal(switch.onRegion, nil)
		assert.equal(switch.configurable, true)
		assert.equal(switch.update, true)
		assert.equal(switch.drawDisabled, false)
		assert.equal(switch.autoResetEnabled, false)
		assert.equal(switch.configureSound, nil)
		assert.truthy(rawequal(switch.group, BlockGroup.logic))
		assert.equal(switch.envEnabled, Env.any)

		local fake: any = { enabled = true }
		switch.configurations:get(Block.BOOLEAN)(fake, false)
		assert.equal(fake.enabled, false, "the config is the building's enabled")
		switch.configurations:get(Block.BOOLEAN)(fake, true)
		assert.equal(fake.enabled, true)

		accessibleCases(switch)
	end,

	["MemoryBlock has upstream's defaults and capacity sense"] = function()
		build()
		local memory = MemoryBlock.new("memoryish")
		assert.truthy(MemoryBlock.instanceOf(memory))
		assert.truthy(Block.instanceOf(memory))
		assert.equal(memory.memoryCapacity, 32)
		assert.equal(memory.destructible, true)
		assert.equal(memory.solid, true)
		assert.truthy(rawequal(memory.group, BlockGroup.logic))
		assert.equal(memory.drawDisabled, false)
		assert.equal(memory.envEnabled, Env.any)
		assert.equal(memory.canOverdrive, false)

		assert.equal(memory:sense(LAccess.memoryCapacity), 32)
		memory.memoryCapacity = 512
		assert.equal(memory:sense(LAccess.memoryCapacity), 512, "the block's own capacity")
		assert.errors(function()
			memory:sense(LAccess.health)
		end, "not yet ported (logic)", "every other sense is Block's, until logic lands")

		accessibleCases(memory)
	end,

	["MessageBlock's config trims, caps newlines and refuses the long"] = function()
		build()
		local message = MessageBlock.new("messageish")
		assert.truthy(MessageBlock.instanceOf(message))
		assert.equal(message.maxTextLength, 400)
		assert.equal(message.maxNewlines, 24)
		assert.equal(message.configurable, true)
		assert.equal(message.solid, true)
		assert.equal(message.destructible, true)
		assert.truthy(rawequal(message.group, BlockGroup.logic))
		assert.equal(message.drawDisabled, false)
		assert.equal(message.envEnabled, Env.any)

		local config = message.configurations:get(Block.STRING)
		local tile: any = { message = "old" }
		config(tile, "  hi there\n\nbye  ")
		assert.equal(tile.message, "hi there\n\nbye", "trimmed at both ends")

		config(tile, string.rep("x", 401))
		assert.equal(tile.message, "hi there\n\nbye", "past maxTextLength is refused whole")
		config(tile, string.rep("y", 400))
		assert.equal(#tile.message, 400, "exactly the maximum is taken")

		-- Thirty lines in, trimmed to twenty-nine newlines, of which the first 25 are kept.
		config(tile, string.rep("a\n", 30))
		local newlines = 0
		for _ in string.gmatch(tile.message, "\n") do
			newlines += 1
		end
		assert.equal(newlines, 25, "the counter passes maxNewlines before it is compared")
		assert.equal(string.sub(tile.message, 1, 3), "a\na")
		assert.truthy(string.find(tile.message, "aaaaa", 1, true) ~= nil, "the dropped newlines join their lines")

		message.privileged = true
		config(tile, "secret")
		assert.truthy(string.find(tile.message, "secret", 1, true) == nil, "an inaccessible message keeps its text")
		message.privileged = false
		accessibleCases(message)
	end,

	["LogicDisplay has upstream's data, commands and clip"] = function()
		build()
		local display = LogicDisplay.new("displayish")
		assert.truthy(LogicDisplay.instanceOf(display))
		assert.truthy(Block.instanceOf(display))
		assert.equal(display.maxSides, 25)
		assert.equal(display.displaySize, 64)
		assert.equal(display.scaleFactor, 1)
		assert.truthy(rawequal(display.backgroundColor, Pal.darkerMetal))
		assert.equal(display.update, true)
		assert.equal(display.solid, true)
		assert.equal(display.canOverdrive, false)
		assert.truthy(rawequal(display.group, BlockGroup.logic))
		assert.equal(display.drawDisabled, false)
		assert.equal(display.envEnabled, Env.any)

		assert.equal(LogicDisplay.commandClear, 0)
		assert.equal(LogicDisplay.commandColorPack, 2)
		assert.equal(LogicDisplay.commandImage, 10)
		assert.equal(LogicDisplay.commandResetTransform, 15)
		assert.equal(LogicDisplay.displayDrawType, 30)
		assert.equal(LogicDisplay.scaleStep, f32(0.05))
		local types = LogicDisplay.GraphicsType
		assert.equal(types.clear.ordinal, 0)
		assert.equal(types.col.ordinal, LogicDisplay.commandColorPack, "the virtual command's type")
		assert.equal(types.reset.ordinal, LogicDisplay.commandResetTransform)
		assert.equal(#types.all, 16)
		assert.truthy(rawequal(types.all[12], types.print), "all is values(), in ordinal order")

		assert.equal(LogicDisplay.unpackSign(0), 0)
		assert.equal(LogicDisplay.unpackSign(511), 511, "nine magnitude bits, all set")
		assert.equal(LogicDisplay.unpackSign(513), -1, "the tenth bit is the sign")
		assert.equal(LogicDisplay.unpackSign(1023), -511)
		assert.equal(LogicDisplay.unpackSign(1024 + 5), 5, "bits past the tenth are dropped")

		display.displaySize = 80
		display:init()
		assert.equal(display.clipSize, 80, "init clips to the display, Draw.scl being 1")
		display.displaySize = 4
		display:init()
		assert.equal(display.clipSize, 80, "and never shrinks the clip")

		LogicDisplay.displays:add(display)
		Events.fire(EventType.ResetEvent.new())
		assert.equal(LogicDisplay.displays.size, 0, "the static block's reset clears the list")
	end,

	["TileableLogicDisplay is a small display that links"] = function()
		build()
		local display = TileableLogicDisplay.new("tileish")
		assert.truthy(TileableLogicDisplay.instanceOf(display))
		assert.truthy(LogicDisplay.instanceOf(display))
		assert.equal(display.maxDisplayDimensions, 16)
		assert.equal(display.tileRegion, nil, "its 47 regions load with the atlas")
		assert.equal(display.backRegion, nil)
		assert.equal(display.frameSize, 6)
		assert.equal(display.displaySize, 32, "set over LogicDisplay's 64")
		assert.equal(display.allowRectanglePlacement, true)
		assert.equal(display.maxSides, 25, "LogicDisplay's own")

		assert.truthy(
			not rawequal(TileableLogicDisplay.displays, LogicDisplay.displays),
			"its displays hide its parent's"
		)
		local merged = TileableLogicDisplay.MergeBuffer.new(nil, 1, 2, 3, 4)
		assert.equal(merged.buffer, nil)
		assert.equal(merged:toString(), "MergeBuffer{x=1, y=2, width=3, height=4}")
		assert.errors(function()
			TileableLogicDisplay.linkDisplays({})
		end, "not yet ported (buildings)")
	end,

	["CanvasBlock packs its palette at init and its pixels by bits"] = function()
		build()
		local canvas = CanvasBlock.new("canvasish")
		assert.truthy(CanvasBlock.instanceOf(canvas))
		assert.truthy(Block.instanceOf(canvas))
		assert.equal(canvas.padding, 0)
		assert.equal(canvas.canvasSize, 8)
		assert.equal(#canvas.palette, 8)
		assert.equal(canvas.palette[1], int32(0x362944FF))
		assert.equal(canvas.palette[2], int32(0xC45D9FFF), "a palette int is signed")
		assert.equal(canvas.palette[8], int32(0xF0F6E8FF))
		assert.equal(canvas.bitsPerPixel, 0, "until init")
		assert.equal(canvas.colorToIndex.size, 0)
		assert.equal(canvas.side1, nil)
		assert.equal(canvas.corner2, nil)
		assert.equal(canvas.previewPixmap, nil)
		assert.equal(canvas.tempBlend, 0)
		assert.equal(canvas.configurable, true)
		assert.equal(canvas.destructible, true)
		assert.equal(canvas.canOverdrive, false)
		assert.equal(canvas.solid, true)

		canvas:setPaletteFromString("362944\nc45d9f")
		assert.equal(#canvas.palette, 2)
		assert.equal(canvas.palette[1], int32(0x362944FF), "parsed as hex, shifted over a full alpha")
		assert.equal(canvas.palette[2], int32(0xC45D9FFF))

		canvas:setPaletteFromString("111111\n222222\n333333\n444444\n555555")
		canvas.size = 2
		canvas.padding = f32(3.5)
		canvas:init()
		assert.equal(canvas.bitsPerPixel, 3, "five colors round up to eight slots")
		assert.equal(canvas.colorToIndex:get(canvas.palette[1]), 0, "indices are Java's, from 0")
		assert.equal(canvas.colorToIndex:get(canvas.palette[5]), 4)
		assert.equal(canvas.clipSize, initializedBlock("canvas").clipSize, "Block's clip beats size * 8 - padding")

		-- Pixels 1, 2, 3 at three bits each, least significant first: byte 0b11010001.
		local data = buffer.create(2)
		buffer.writeu8(data, 0, 209)
		assert.equal(canvas:getByte(data, 0), 1)
		assert.equal(canvas:getByte(data, 3), 2)
		assert.equal(canvas:getByte(data, 6), 3, "a pixel can straddle two bytes")

		local fake: any = { data = buffer.create(2), invalidated = false }
		local incoming = buffer.create(2)
		buffer.writeu8(incoming, 0, 7)
		canvas.configurations:get(Block.BYTE_ARRAY)(fake, incoming)
		assert.equal(buffer.readu8(fake.data, 0), 7, "a same-length config is copied in")
		assert.equal(fake.invalidated, true)
		fake.invalidated = false
		canvas.configurations:get(Block.BYTE_ARRAY)(fake, buffer.create(3))
		assert.equal(buffer.readu8(fake.data, 0), 7, "another length is ignored")
		assert.equal(fake.invalidated, false)
		assert.errors(function()
			canvas:makePixmap(data, nil)
		end, "not yet ported (Pixmap)")
	end,

	["LogicBlock has upstream's defaults and accessibility"] = function()
		build()
		local processor = LogicBlock.new("processorish")
		assert.truthy(LogicBlock.instanceOf(processor))
		assert.truthy(Block.instanceOf(processor))
		assert.equal(processor.maxInstructionScale, 5)
		assert.equal(processor.instructionsPerTick, 1)
		assert.equal(processor.maxInstructionsPerTick, 40)
		assert.equal(processor.range, 80)
		assert.equal(LogicBlock.maxNameLength, 32)
		assert.equal(processor.update, true)
		assert.equal(processor.solid, true)
		assert.equal(processor.configurable, true)
		assert.truthy(rawequal(processor.group, BlockGroup.logic))
		assert.equal(processor.schematicPriority, 5)
		assert.equal(processor.ignoreResizeConfig, true)
		assert.equal(processor.drawCached, true)
		assert.equal(processor.drawDynamic, false)
		assert.equal(processor.envEnabled, Env.any)

		accessibleCases(processor)
		processor.privileged = true
		local state: any = Vars.state
		state.playtestingMap = {}
		assert.equal(processor:accessible(), true, "a playtesting map opens a world processor too")
		state.playtestingMap = nil
		assert.equal(processor:checkForceDark(nil), true, "an inaccessible processor is darkened")
		processor.privileged = false
		assert.equal(processor:checkForceDark(nil), false)
		processor.privileged = true
		processor:drawPlace(0, 0, 0, true) -- upstream draws nothing for a privileged processor
		processor.privileged = false
		assert.errors(function()
			processor:drawPlace(0, 0, 0, true)
		end, "not yet ported (rendering)")
	end,

	["LogicBlock names its links and sets their variables"] = function()
		build()
		assert.equal(LogicBlock.getLinkName({ name = "conveyor" }), "conveyor")
		assert.equal(LogicBlock.getLinkName({ name = "micro-processor" }), "processor", "the last word")
		assert.equal(LogicBlock.getLinkName({ name = "foo-large" }), "foo", "'large' is filtered out")
		assert.equal(LogicBlock.getLinkName({ name = "a-b-large" }), "b")
		assert.equal(LogicBlock.getLinkName({ name = "item-2" }), "item", "and a trailing number")
		assert.equal(LogicBlock.getLinkName({ name = "logic-display" }), "display")

		local link = LogicBlock.LogicLink.new(3, -2, "conveyor1", true)
		assert.equal(link.lastBuild, nil)
		assert.equal(link.logicVar, nil)
		local copy = link:copy()
		assert.truthy(not rawequal(copy, link))
		assert.equal(copy.x, 3)
		assert.equal(copy.y, -2)
		assert.equal(copy.name, "conveyor1")
		assert.equal(copy.valid, true)

		local got: { any } = {}
		local var: any = {
			setlink = function(_var: any, value: any)
				table.insert(got, value)
			end,
		}
		local exec: any = {
			optionalVar = function(_exec: any, name: string): any
				return if name == "conveyor1" then var else nil
			end,
		}
		link:trySet(exec, "first")
		assert.truthy(rawequal(link.logicVar, var), "the variable is found by name once")
		exec.optionalVar = function(_exec: any, _name: string): any
			return nil
		end
		link:trySet(exec, "second")
		assert.equal(table.concat(got, ","), "first,second", "then the found variable is reused")
		local unlinked = LogicBlock.LogicLink.new(0, 0, "missing1", false)
		unlinked:trySet(exec, "never")
		assert.equal(unlinked.logicVar, nil, "no variable of that name, nothing set")
	end,

	["LogicBlock's configs guard on privilege, length and accessibility"] = function()
		build()
		local processor = LogicBlock.new("processorish")
		local read: { any } = {}
		local fake: any = {
			tag = nil,
			iconTag = 0,
			readCompressed = function(_build: any, data: buffer, relative: boolean)
				table.insert(read, { data, relative })
			end,
		}
		local bytes = buffer.fromstring("print 1")
		processor.configurations:get(Block.BYTE_ARRAY)(fake, bytes)
		assert.equal(#read, 1)
		assert.truthy(rawequal(read[1][1], bytes))
		assert.equal(read[1][2], true, "a config's links are relative")

		processor.configurations:get(Block.STRING)(fake, "ignored while unprivileged")
		assert.equal(fake.tag, nil, "a tag is a world processor's only")
		processor.privileged = true
		Vars.state.rules.editor = true
		processor.configurations:get(Block.STRING)(fake, string.rep("t", 31))
		assert.equal(#fake.tag, 31, "under maxNameLength is taken")
		processor.configurations:get(Block.STRING)(fake, string.rep("u", 32))
		assert.equal(fake.tag, string.rep("t", 31), "at maxNameLength is refused")
		processor.configurations:get(Block.STRING)(fake, nil)
		assert.equal(fake.tag, string.rep("t", 31), "and a missing tag changes nothing")
		processor.configurations:get(Block.CHARACTER)(fake, 9731)
		assert.equal(fake.iconTag, 9731, "the icon tag is its code unit")

		Vars.state.rules.editor = false
		processor.configurations:get(Block.BYTE_ARRAY)(fake, bytes)
		assert.equal(#read, 1, "inaccessible, the code config does not reach the building")
		processor.configurations:get(Block.STRING)(fake, "nope")
		assert.equal(fake.tag, string.rep("t", 31))
		processor.configurations:get(Block.INTEGER)(fake, 0) -- inaccessible: refused before the world
		Vars.state.rules.editor = true
		assert.errors(function()
			processor.configurations:get(Block.INTEGER)(fake, 0)
		end, "not yet ported (buildings)", "past accessibility, linking needs the buildings")
	end,

	["LogicBlock's code compression round-trips through pointConfig"] = function()
		build()
		local processor = LogicBlock.new("processorish")
		local links = Seq.with(
			LogicBlock.LogicLink.new(1, 2, "conveyor1", true),
			LogicBlock.LogicLink.new(-3, 4, "switch1", true)
		)
		local compressed = LogicBlock.compress("set x 1\nprint x", links)
		assert.truthy(buffer.len(compressed) > 0)

		local identity = processor:pointConfig(compressed, function(_point: any) end)
		assert.equal(buffer.tostring(identity), buffer.tostring(compressed), "unmoved links recompress identically")

		local shifted = processor:pointConfig(compressed, function(point: any)
			point.x += 10
			point.y -= 1
		end)
		local expected = LogicBlock.compress(
			"set x 1\nprint x",
			Seq.with(
				LogicBlock.LogicLink.new(11, 1, "conveyor1", true),
				LogicBlock.LogicLink.new(7, 3, "switch1", true)
			)
		)
		assert.equal(
			buffer.tostring(shifted),
			buffer.tostring(expected),
			"the transformer moves every link, code intact"
		)
		assert.equal(
			buffer.tostring(LogicBlock.compress(buffer.fromstring("set x 1\nprint x"), links)),
			buffer.tostring(compressed),
			"compress of bytes is compress of the same code"
		)

		local garbage = buffer.fromstring("not zlib at all")
		assert.truthy(
			rawequal(processor:pointConfig(garbage, function(_point: any) end), garbage),
			"malformed data passes through"
		)
		assert.equal(processor:pointConfig("a string config", function(_point: any) end), "a string config")
		assert.equal(processor:pointConfig(42, function(_point: any) end), 42)
	end,

	["each block's setStats adds Java's entries"] = function()
		build()
		-- Vectors.java's blockstats: each block allocated with what Block.setStats reads set the
		-- same way (size 2, no requirements or consumers, items and liquids held, not synthetic).
		local function statBlock(block: any): any
			block.size = 2
			block.update = false
			block.destructible = false
			block.requirements = {}
			block.consumers = {}
			block.hasItems = true
			block.itemCapacity = 10
			block.hasLiquids = true
			block.liquidCapacity = 20
			block.instantTransfer = false
			return block
		end
		local byName: { [string]: any } = {}
		local processor = statBlock(LogicBlock.new("statshape-logic-block"))
		processor.range = 80
		processor.instructionsPerTick = 8
		byName.logicBlock = processor
		local privileged = statBlock(LogicBlock.new("statshape-logic-block-privileged"))
		privileged.range = 80
		privileged.instructionsPerTick = 8
		privileged.privileged = true
		byName.logicBlockPrivileged = privileged
		local memory = statBlock(MemoryBlock.new("statshape-memory-block"))
		memory.memoryCapacity = 32
		byName.memoryBlock = memory
		local display = statBlock(LogicDisplay.new("statshape-logic-display"))
		display.displaySize = 64
		byName.logicDisplay = display

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.blockstats do
			local block = byName[want.name]
			if block == nil then
				continue -- the other families' cases are their own specs'
			end
			block:setStats()
			assert.equal(statshape.shape(block.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 4, "every Java logic case replayed")

		-- A tileable display inherits LogicDisplay's line, as Java's does.
		local tileable = statBlock(TileableLogicDisplay.new("statshape-tileable-display"))
		tileable.displaySize = 64
		tileable:setStats()
		assert.equal(
			statshape.shape(tileable.stats),
			statshape.shape(display.stats),
			"a tileable display's stats are a display's"
		)
	end,

	["every logic block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose logic blocks this test holds to the dump.
		local skip = {
			bullet = true,
			effect = true,
			item = true,
			liquid = true,
			planet = true,
			sector = true,
			status = true,
			techtree = true,
			unit = true,
			unitCommand = true,
			unitStance = true,
			weather = true,
		}
		local ours = {
			["mindustry.world.blocks.logic.CanvasBlock"] = true,
			["mindustry.world.blocks.logic.LogicBlock"] = true,
			["mindustry.world.blocks.logic.LogicDisplay"] = true,
			["mindustry.world.blocks.logic.MemoryBlock"] = true,
			["mindustry.world.blocks.logic.MessageBlock"] = true,
			["mindustry.world.blocks.logic.SwitchBlock"] = true,
			["mindustry.world.blocks.logic.TileableLogicDisplay"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet
				-- from Block.postInit instead, and is held to the dump below (PowerBlocks.spec).
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, each block's shownPlanets is Java's, and
		-- init's wiring is real: the canvases' bits per pixel and the displays' clips.
		local content = Vars.content
		assert.truthy(MessageBlock.instanceOf(content:block("message")))
		assert.truthy(SwitchBlock.instanceOf(content:block("switch")))
		assert.truthy(LogicBlock.instanceOf(content:block("micro-processor")))
		assert.truthy(LogicBlock.instanceOf(content:block("world-processor")))
		assert.truthy(MemoryBlock.instanceOf(content:block("memory-cell")))
		assert.truthy(LogicDisplay.instanceOf(content:block("logic-display")))
		assert.truthy(TileableLogicDisplay.instanceOf(content:block("tile-logic-display")))
		assert.truthy(CanvasBlock.instanceOf(content:block("canvas")))
		assert.equal((content:block("canvas") :: any).bitsPerPixel, initializedBlock("canvas").bitsPerPixel)
		assert.equal((content:block("large-canvas") :: any).bitsPerPixel, initializedBlock("large-canvas").bitsPerPixel)
		assert.equal((content:block("logic-display") :: any).clipSize, initializedBlock("logic-display").clipSize)
		assert.equal((content:block("world-processor") :: any).privileged, true)
		local names = {
			"message",
			"switch",
			"micro-processor",
			"logic-processor",
			"hyper-processor",
			"memory-cell",
			"memory-bank",
			"logic-display",
			"large-logic-display",
			"tile-logic-display",
			"canvas",
			"large-canvas",
			"reinforced-message",
			"world-processor",
			"world-cell",
			"world-message",
			"world-switch",
		}
		for _, name in names do
			local block = content:block(name)
			assert.truthy(block ~= nil, name)
			assert.equal(ContentData.isStandIn(block), false, name)
			assert.equal(
				parity.compare(initializedBlock(name).shownPlanets, block.shownPlanets),
				nil,
				`{name}'s shownPlanets`
			)
		end
	end,
}
