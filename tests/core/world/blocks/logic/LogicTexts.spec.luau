--!strict
-- Rodustry: original file (GPL-3.0).
-- What logic's blocks do with fonts and the interface, against upstream's: a message's text and its edit dialog, a world
-- processor's tag and icon, a display's characters, a canvas's edit button, and what a screen of tiles that's too large
-- says. The "blocks" case of tools/extract/VectorsSystemsDialogs.java.
local assert = require("../../../../assert")
local dialogs = require("../../../../dialogs")
local keep = require("../../../../keep")
local logicdialogs = require("../../../../logicdialogs")
local scenes = require("../../../../scenes")
local screens = require("../../../../screens")
local Blocks = require("../../../../../src/core/content/Blocks") :: any
local Camera = require("../../../../../src/core/arc/graphics/Camera")
local Core = require("../../../../../src/core/arc/Core") :: any
local DisplayCmd = require("../../../../../src/core/logic/DisplayCmd")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local Events = require("../../../../../src/core/arc/Events")
local EventType = require("../../../../../src/core/game/EventType")
local Fonts = require("../../../../../src/core/ui/Fonts") :: any
local Iconc = require("../../../../../src/core/gen/Iconc") :: any
local Liquids = require("../../../../../src/core/content/Liquids") :: any
local LogicDisplay = require("../../../../../src/core/world/blocks/logic/LogicDisplay")
local Player = require("../../../../../src/core/entities/Player") :: any
local Rules = require("../../../../../src/core/game/Rules")
local Table = require("../../../../../src/core/arc/scene/ui/layout/Table") :: any
local Team = require("../../../../../src/core/game/Team")
local TextArea = require("../../../../../src/core/arc/scene/ui/TextArea")
local Tile = require("../../../../../src/core/world/Tile")
local Time = require("../../../../../src/core/arc/util/Time")
local UI = require("../../../../../src/core/core/UI") :: any
local Vars = require("../../../../../src/core/Vars") :: any
local World = require("../../../../../src/core/core/World")

local MESSAGE, WORLD_MESSAGE, WORLD_PROCESSOR, PROCESSOR, DISPLAY, TILES = 1, 2, 3, 4, 6, 7
local BLOCKS = {
	"message",
	"worldMessage",
	"worldProcessor",
	"microProcessor",
	"canvas",
	"logicDisplay",
	"tileLogicDisplay",
}

-- VectorsUiStyles.str, of the texts here.
local function str(text: string): string
	return '"' .. string.gsub(text, "%c", function(c)
		return string.format("\\u%04x", string.byte(c))
	end) .. '"'
end

-- A display's buffer, as the recorder has one: it says when it's drawn on.
local function fakeBuffer(): any
	return {
		begin = function()
			dialogs.tell("begin")
		end,
		end_ = function()
			dialogs.tell("end")
		end,
		getWidth = function()
			return 80
		end,
		getHeight = function()
			return 60
		end,
	}
end

return keep({ Core, Vars, Time }, {
	["texts, tags, icons, characters and edit buttons are upstream's"] = function()
		logicdialogs.content()
		local texts = logicdialogs.vectors().texts
		local bs: { any } = {}
		local wanted: any = nil

		logicdialogs.play("blocks", function()
			dialogs.all = {}
			Vars.world = World.new()
			Vars.player = Player.create()
			Vars.player.team = Team.crux
			Vars.state.rules = Rules.new()
			Vars.renderer = { pixelate = false }
			for i, name in BLOCKS do
				local block = Blocks[name]
				local b = block:newBuilding()
				b:create(block, Team.sharded)
				b.tile = Tile.new(5 + (i - 1) * 7, 9 + i - 1)
				b.tile.build = b
				b.x, b.y = b.tile:worldx() + block.offset, b.tile:worldy() + block.offset
				bs[i] = b
			end
			for i = MESSAGE, WORLD_MESSAGE do
				bs[i].deselect = function()
					dialogs.tell("deselects")
				end
			end
			bs[DISPLAY].buffer = fakeBuffer()
			Events.on(EventType.ConfigEvent, function(e: any)
				if e.tile == bs[MESSAGE] or e.tile == bs[WORLD_MESSAGE] then
					dialogs.tell(`config {str(e.value)} {str(e.tile.message:toString())}`)
				end
			end)
			function scenes.pointer.getTextInput(_self: any, input: any)
				wanted = input
				dialogs.tell(`asks {str(input.text)} {input.multiline} {input.maxLength}`)
			end
			Core.camera = Camera.new()
			Core.camera.position:set(100, 60)
			Core.camera:resize(320, 180)
			Core.camera:update()
			Core.scene.marginLeft, Core.scene.marginBottom = 3, 5
		end, {
			said = function(v)
				bs[MESSAGE]:handleString(texts[v + 1])
			end,
			select = function(v)
				Draw.color(0.25, 0.5, 0.75, 1)
				bs[v + 1]:drawSelect()
				local font = Fonts.outline
				dialogs.tell(
					`{screens.bits(Draw.getColor():toFloatBits(), font:getScaleX())} {font:usesIntegerPositions()}`
				)
				Draw.reset()
			end,
			pixelate = function(v)
				Vars.renderer.pixelate = v > 0
			end,
			editor = function(v)
				Vars.state.rules.editor = v > 0
			end,
			tag = function(v)
				bs[WORLD_PROCESSOR].tag, bs[PROCESSOR].tag = texts[v + 1], texts[v + 1]
			end,
			icon = function(v)
				local icon = ({
					0,
					0xf000 + Liquids.water.id,
					Iconc.pencil,
					0xf000 + Liquids.slag.id,
					0xf000 + Liquids.oil.id,
				})[v + 1]
				bs[WORLD_PROCESSOR].iconTag, bs[PROCESSOR].iconTag = icon, icon
			end,
			lack = function(_v)
				Fonts.iconLarge:getData():setGlyph(0xf8d4, nil)
			end,
			print = function(v)
				local ch = math.abs(v) + (if v < 0 then 512 else 0)
				bs[DISPLAY].commands:addLast(DisplayCmd.get(LogicDisplay.commandPrint, 11, 512 + 7, ch, 0, 0, 0))
				bs[DISPLAY]:processCommands()
			end,
			config = function(v)
				local into = Table.new()
				bs[v + 1]:buildConfiguration(into)
				Core.scene:add(into)
				into:pack()
				bs[v + 1]:updateTableAlign(into)
			end,
			clear = function(_v)
				Core.scene.root:clearChildren()
			end,
			typed = function(v)
				local area = dialogs.nth(TextArea, 0)
				Core.scene:setKeyboardFocus(area)
				Core.scene:keyTyped(v)
				dialogs.tell(str(area:getText()))
			end,
			write = function(v)
				dialogs.type(0, texts[v + 1])
			end,
			gone = function(v)
				bs[MESSAGE].tile.build = if v > 0 then nil else bs[MESSAGE]
			end,
			answer = function(v)
				wanted.accepted(texts[v + 1])
			end,
			label = function(v)
				local tiles = bs[TILES]
				local max = tiles.block.maxDisplayDimensions
				tiles.tilesWidth = if v == 1 or v == 3 then max + 1 else max
				tiles.tilesHeight = if v >= 2 then max + 1 else max
				local into = Table.new()
				tiles:display(into)
				into:pack()
				Core.scene:add(into)
			end,
		})
	end,

	-- The port's own (UI.printed): Roblox has every text filtered that another player sees.
	["a message shows, and offers to edit, what the host says this player may see"] = function()
		logicdialogs.content()
		local b = Blocks.message:newBuilding()
		b:create(Blocks.message, Team.sharded)
		b.message:append("a word")
		local configured: { string } = {}
		function b.configure(_self: any, text: string)
			table.insert(configured, text)
		end
		b.deselect = function() end
		local input, formatIcons, renderer = Core.input, UI.formatIcons, Vars.renderer
		local answer, typed, wanted, drawn = "", "", nil :: any, nil :: string?
		UI.printed = function(text: string): string
			assert.equal(text, "a word")
			return answer
		end
		Vars.mobile = true
		Vars.renderer = { pixelate = false }
		Core.input = {
			getTextInput = function(_self: any, asked: any)
				wanted = asked.text
				asked.accepted(typed)
			end,
		}
		local function edit(shown: string, write: string)
			answer, typed = shown, write
			b:buildConfiguration({
				button = function(_self: any, _icon: any, _style: any, run: () -> ()): any
					run()
					return { size = function() end }
				end,
			})
		end
		local outline = Fonts.outline
		local font: any = { usesIntegerPositions = function() end, setUseIntegerPositions = function() end }
		function font.getData(): any
			return { setScale = function() end }
		end
		Fonts.outline = font
		local ok, err = pcall(function()
			edit("", "")
			assert.equal(wanted, "")
			edit("a ####", "a ####")
			assert.equal(wanted, "a ####")
			assert.equal(configured, {}, "what a player left as it was isn't written")
			edit("a ####", "other")
			assert.equal(configured, { "other" })

			UI.formatIcons = function(text: string): string
				drawn = text
				error("drawn", 0)
			end
			pcall(b.drawSelect, b)
			assert.equal(drawn, "a ####")
		end)
		Fonts.outline = outline
		Core.input, UI.formatIcons, UI.printed, Vars.renderer, Vars.mobile = input, formatIcons, nil, renderer, false
		if not ok then
			error(err, 0)
		end
	end,
})
