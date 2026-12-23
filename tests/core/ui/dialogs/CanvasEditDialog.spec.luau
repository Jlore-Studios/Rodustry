--!strict
-- Rodustry: original file (GPL-3.0).
-- CanvasEditDialog against upstream's: the "canvas", "large" and "mobile" cases of
-- tools/extract/VectorsSystemsDialogs.java, which press, drag, fill, and read and write images.
local assert = require("../../../assert")
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local logicdialogs = require("../../../logicdialogs")
local scenes = require("../../../scenes")
local Blocks = require("../../../../src/core/content/Blocks") :: any
local ByteArrayInputStream = require("../../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../../src/core/java/ByteArrayOutputStream")
local CanvasEditDialog = require("../../../../src/core/ui/dialogs/CanvasEditDialog")
local Core = require("../../../../src/core/arc/Core") :: any
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local Fi = require("../../../../src/core/arc/files/Fi")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Num = require("../../../../src/core/java/Num")
local Pixmap = require("../../../../src/core/arc/graphics/Pixmap")
local Team = require("../../../../src/core/game/Team")
local Tile = require("../../../../src/core/world/Tile")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars") :: any
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local World = require("../../../../src/core/core/World")

local f32, idiv = Num.f32, Num.idiv

local function hex(bytes: buffer): string
	return (string.gsub(buffer.tostring(bytes), ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

-- The picture a Fi of the test's was written.
local Written: any = setmetatable({}, ByteArrayOutputStream :: any)
Written.__index = Written
function Written.close(self: any)
	local pix = Pixmap.new(self:toByteArray())
	local colors = {}
	for i = 0, pix.width * pix.height - 1 do
		colors[i + 1] = string.format("%x,", pix:get(i % pix.width, i // pix.width) % 4294967296)
	end
	dialogs.tell(`writes {pix.width}x{pix.height} {table.concat(colors)}`)
end

local Memory: any = setmetatable({}, Fi :: any)
Memory.__index = Memory
function Memory.read(self: any): any
	local text = string.gsub(logicdialogs.vectors().files[self:name()], "..", function(byte)
		return string.char(tonumber(byte, 16) :: number)
	end)
	return ByteArrayInputStream.new(buffer.fromstring(text))
end
function Memory.write(self: any, _append: boolean): any
	if string.sub(self:name(), 1, 2) == "no" then
		error("ArcRuntimeException: no", 0)
	end
	return setmetatable(ByteArrayOutputStream.new() :: any, Written)
end

local function file(name: string): any
	return setmetatable(Fi.new(name) :: any, Memory)
end

local function play(case: string, name: string, prefix: string, mobile: boolean)
	logicdialogs.content()
	local block = Blocks[name]
	local images = { `{prefix}big`, `{prefix}tall`, `{prefix}small`, `{prefix}same`, `{prefix}flat`, "bad" }
	local build: any = nil
	local dialog: any = nil
	local function open()
		dialog = CanvasEditDialog.new(build)
		dialogs.all = { dialog }
	end

	-- a pixel's middle, by its x times 100 and its y, both from the area's bottom left
	local function at(v: number): (number, number)
		local area = dialog.cont:getChildren():first():getChildren():first()
		local size = block.canvasSize
		local p = Core.scene:stageToScreenCoordinates(
			area:localToStageCoordinates(
				Vec2.new(
					f32(f32((v // 100 + 0.5) * area:getWidth()) / size),
					f32(f32((v % 100 + 0.5) * area:getHeight()) / size)
				)
			)
		)
		return Num.toInt(p.x), Num.toInt(p.y)
	end
	local function down(v: number, button: any)
		local x, y = at(v)
		dialogs.tell(tostring(Core.scene:touchDown(x, y, 0, button)))
	end

	local function up(v: number, button: any)
		local x, y = at(v)
		dialogs.tell(tostring(Core.scene:touchUp(x, y, 0, button)))
	end

	logicdialogs.play(case, function()
		Vars.mobile = mobile
		Vars.world = World.new()
		build = block:newBuilding()
		build:create(block, Team.sharded)
		local tile = Tile.new(5, 5)
		build.tile = tile
		build.x, build.y = 40, 40
		tile.build = build
		for i = 0, block.canvasSize * block.canvasSize - 1 do
			build:setPixel(i, idiv(i * i, 7) % #block.palette)
		end
		Events.on(EventType.ConfigEvent, function(e: any)
			if e.tile == build then
				dialogs.tell(`config {if e.player == nil then "null" else "?"} {hex(e.value)}`)
			end
		end)
		open()
	end, {
		press = function(v)
			down(v, KeyCode.mouseLeft)
		end,
		middle = function(v)
			down(v, KeyCode.mouseMiddle)
			local x, y = at(v)
			Core.scene:touchUp(x, y, 0, KeyCode.mouseMiddle)
		end,
		grab = function(v)
			down(v, KeyCode.mouseMiddle)
		end,
		free = function(v)
			up(v, KeyCode.mouseRight)
		end,
		drop = function(v)
			up(v, KeyCode.mouseMiddle)
		end,
		right = function(v)
			down(v, KeyCode.mouseRight)
		end,
		drag = function(v)
			local x, y = at(v)
			dialogs.tell(tostring(Core.scene:touchDragged(x, y, 0)))
		end,
		release = function(v)
			up(v, KeyCode.mouseLeft)
		end,
		point = function(v)
			scenes.pointer.x, scenes.pointer.y = at(v)
		end,
		pixels = function()
			local pix = dialog.pix
			local letters = {}
			for i = 0, pix.width * pix.height - 1 do
				local color = pix:get(i % pix.width, i // pix.width)
				letters[i + 1] = string.char(96 + (table.find(block.palette, color) or 0))
			end
			-- what is on the screen is what will be sent
			local image = dialog.texture.image
			assert.equal(hex(image.pixels), hex(pix.pixels), "the texture")
			dialogs.tell(`{table.concat(letters)} {Num.int32(dialog.curColor)} {dialog.modified}`)
		end,
		gone = function(v)
			build.tile.build = if v > 0 then nil else build
		end,
		choose = function(v)
			logicdialogs.asked:handleChooseResult({ file(images[v + 1]) })
		end,
		write = function(v)
			logicdialogs.asked:handleChooseResult({ file(if v > 0 then "none" else "yes") })
		end,
		open = open,
	})
end

return keep({ Core, Vars, Time }, {
	["a canvas is drawn on, filled, read and written as upstream does"] = function()
		play("canvas", "canvas", "canvas-", false)
	end,

	["a large canvas is drawn on as upstream does"] = function()
		play("large", "largeCanvas", "large-canvas-", false)
	end,

	["a phone's canvas is as big as upstream's"] = function()
		play("mobile", "canvas", "canvas-", true)
	end,
})
