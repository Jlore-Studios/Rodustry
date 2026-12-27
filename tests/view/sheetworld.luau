--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what paints sheets (Strides, Bodies): a world whose units are drawn into a list, with made up pixels for every sprite and
-- an image that keeps what was painted, and the color of any point of a list, looked up without what paints the sheets.
local Bodies: any = require("../../src/view/Bodies")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local Pictures: any = require("../../src/view/Pictures")
local Sheets: any = require("../../src/view/Sheets")
local Strides: any = require("../../src/view/Strides")
local Threads: any = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local busyworld = require("../roblox/busyworld")

local sheetworld = {}

export type Image = { width: number, height: number, pixels: buffer, count: number }
export type Rig = {
	list: any,
	strides: any,
	bodies: any,
	image: Image,
	read: { [string]: number },
	readable: boolean,
}

-- Where the picture's middle is.
local X, Y = 360, 280
sheetworld.X, sheetworld.Y = X, Y

-- What stands for a sprite's pixels: another color and another clearness at each, by its name, and nothing beyond a round edge.
local function pixelAt(
	name: string,
	across: number,
	down: number,
	wide: number,
	high: number
): (number, number, number, number)
	local seed = 0
	for i = 1, #name do
		seed = (seed * 31 + string.byte(name, i)) % 251
	end
	local fromX, fromY = (across + 0.5) / wide * 2 - 1, (down + 0.5) / high * 2 - 1
	local far = fromX * fromX + fromY * fromY
	local alpha = if far > 1
		then 0
		elseif string.find(name, "particle") or string.find(name, "shadow") then 200 * (1 - far)
		else 255
	return (seed + across * 7) % 256, (seed * 3 + down * 5) % 256, (across + down + seed) % 256, math.floor(alpha)
end

local function sizeOf(region: any): (number, number)
	return math.max(1, math.round(math.abs(region.u2 - region.u) * region.texture.width)),
		math.max(1, math.round(math.abs(region.v2 - region.v) * region.texture.height))
end

function sheetworld.world(run: (rig: Rig) -> ())
	local busy = busyworld.new(0, 900, 400)
	local rig: Rig = {
		list = busy.list or Core.batch,
		strides = nil,
		bodies = nil,
		image = { width = 0, height = 0, pixels = buffer.create(0), count = 0 },
		read = {},
		readable = true,
	}
	local time = Time.time
	Threads.setBeside(function(work: () -> ())
		work()
	end)
	local ok, why = pcall(function()
		-- As Pictures.spec has it: the content knows by this what sprites it hasn't found.
		Core.atlas.error = Vars.content:unit("dagger").outlineRegion
		busyworld.look(X, Y, 1)
		Draw.sclField = 1 / 4
		Vars.state.rules.lighting = false
		Draw.reset()
		local sheets = Sheets.new(function(region: any, ready: (any) -> ())
			local name = region.texture.name
			rig.read[name] = (rig.read[name] or 0) + 1
			if not rig.readable then
				ready(nil)
				return
			end
			local wide, high = sizeOf(region)
			local data = buffer.create(wide * high * 4)
			for down = 0, high - 1 do
				for across = 0, wide - 1 do
					local r, g, b, a = pixelAt(name, across, down, wide, high)
					local at = (down * wide + across) * 4
					buffer.writeu8(data, at, r)
					buffer.writeu8(data, at + 1, g)
					buffer.writeu8(data, at + 2, b)
					buffer.writeu8(data, at + 3, a)
				end
			end
			ready({ data = data, width = wide, height = high })
		end, function(width: number, height: number, pixels: buffer, ready: (any) -> ())
			local image = rig.image
			image.width, image.height, image.pixels = width, height, pixels
			image.count += 1
			ready({ Size = { X = width, Y = height }, image = table.clone(image) })
		end)
		-- A spec of Bodies gives them to the pictures.
		rig.strides, rig.bodies = Strides.new(sheets), Bodies.new(sheets)
		rig.list.pictures = Pictures.new()
		rig.list.pictures.strides = rig.strides
		run(rig)
	end)
	Time.time = time
	Threads.setBeside(nil)
	busy.close()
	if not ok then
		error(why, 0)
	end
end

-- Draws units in one picture, as Renderer.drawEntity does.
function sheetworld.drawAll(rig: Rig, units: { any })
	local list, was = rig.list, Core.batch
	rig.strides:begin()
	rig.bodies:begin()
	Core.batch = list
	list:begin()
	list:setSort(true)
	for _, unit in units do
		if list:own(unit) then
			unit:draw()
			list:own(nil)
		end
	end
	Draw.reset()
	Draw.flush()
	list:setSort(false)
	list:finish()
	Core.batch = was
end

-- The color of a point of a list of sprites, each looked up on its own and put over the last. It shares nothing with what paints the sheets.
-- What was painted (world) has its pixels with its texture's object. `only` has the sprites to look at, if not all.
function sheetworld.pointOf(list: any, x: number, y: number, only: { number }?): (number, number, number, number)
	local r, g, b, a = 0, 0, 0, 0
	for n = 0, (if only ~= nil then #only else list.count) - 1 do
		local i = if only ~= nil then only[n + 1] else n
		-- Of a sprite and of a quad, which are both rectangles, turned.
		local bottomX, bottomY = list:corner(i, 0)
		local leftX, topY, color, u, v = list:corner(i, 1)
		local rightX, rightY = list:corner(i, 2)
		local _, _, _, u2, v2 = list:corner(i, 3)
		local function along(toX: number, toY: number): number
			local far = (toX - leftX) ^ 2 + (toY - topY) ^ 2
			return ((x - leftX) * (toX - leftX) + (y - topY) * (toY - topY)) / far
		end
		local across, down = along(rightX, rightY), along(bottomX, bottomY)
		if across < 0 or across >= 1 or down < 0 or down >= 1 then
			continue
		end
		local wide, high = sizeOf({ texture = list:source(i), u = u, v = v, u2 = u2, v2 = v2 })
		local column, row = math.floor(across * wide), math.floor(down * high)
		local object = list:source(i).object
		local image: Image? = if type(object) == "table" then object.image else nil
		local sr, sg, sb, sa
		if image ~= nil then
			local at = ((math.round(v * image.height) + row) * image.width + math.round(u * image.width) + column) * 4
			local pixels = image.pixels
			sr, sg = buffer.readu8(pixels, at), buffer.readu8(pixels, at + 1)
			sb, sa = buffer.readu8(pixels, at + 2), buffer.readu8(pixels, at + 3)
		else
			sr, sg, sb, sa = pixelAt(list:source(i).name, column, row, wide, high)
		end
		local cr, cg, cb, ca = list.components(color)
		local mr, mg, mb, ma = list.components(list:mixColor(i))
		local mixed, alpha = math.min(1, ma / 254), sa / 255 * math.min(1, ca / 254)
		-- As upstream's shader: v_color * mix(c, v_mix_color, its alpha). So what is tinted keeps its tint in a flash.
		sr = (sr * (1 - mixed) + mr * mixed) * cr / 255
		sg = (sg * (1 - mixed) + mg * mixed) * cg / 255
		sb = (sb * (1 - mixed) + mb * mixed) * cb / 255
		local out = alpha + a * (1 - alpha)
		if out > 0 then
			r = (sr * alpha + r * a * (1 - alpha)) / out
			g = (sg * alpha + g * a * (1 - alpha)) / out
			b = (sb * alpha + b * a * (1 - alpha)) / out
		end
		a = out
	end
	return r, g, b, a * 255
end

return sheetworld
