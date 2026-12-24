--!strict
-- Rodustry: original file (GPL-3.0).
-- The lights in the dark, as one EditableImage over the world: what LightRenderer draws between its two steps goes into
-- a LightMap, and the map's picture into the image. SpriteFrame shows it where the darkness goes.
--
-- A light shows as a round glow of its size, whatever region it has: upstream's glow, circle-shadow, is nearly all of
-- them. A line's glow comes as three quads of circle-end: its middle, which says where it is, then its two ends.
local AssetService = game:GetService("AssetService")

local LightMap = require("./LightMap")
local Trials = require("./Trials")

local Lights = {}
Lights.__index = Lights

type Kept = { image: EditableImage? }

export type Lights = typeof(setmetatable(
	{} :: {
		map: LightMap.LightMap,
		-- An image for each size the picture has had: zooming goes through a few. One has none if Roblox gave none.
		images: { [number]: Kept },
		-- How many frames go by from one drawing to the next, and how many have.
		every: number,
		passed: number,
		-- How many of a line's quads are still to come.
		ends: number,
	},
	Lights
))

function Lights.new(every: number): Lights
	return setmetatable({
		map = LightMap.new(),
		images = {},
		every = every,
		passed = every,
		ends = 0,
	}, Lights)
end

-- Starts a frame that sees a box of the world, and may see as far as beside outside it until the next. False if the lights
-- stay as they were.
function Lights.begin(self: Lights, left: number, bottom: number, right: number, top: number, beside: number): boolean
	local map = self.map
	self.passed += 1
	if
		self.passed < self.every
		and left - beside >= map.x
		and bottom - beside >= map.y
		and right + beside <= map.x + map.columns * map.cell
		and top + beside <= map.y + map.rows * map.cell
	then
		return false
	end
	self.passed, self.ends = 0, 0
	map:start(left, bottom, right, top, beside)
	return true
end

-- A command between the two steps.
function Lights.draw(self: Lights, list: any, i: number)
	local kind = list:kind(i)
	if kind == list.SPRITE then
		local x, y, width, height, rotation = list:rect(i)
		if (x + y + width + height + rotation) * 0 == 0 then
			self.map:glow(x, y, width, height, rotation, list:color(i))
		end
	elseif kind == list.QUAD then
		local texture = list:source(i)
		local name = if texture ~= nil then texture.name else "white"
		if name == "circle-end" then
			self.ends = (self.ends + 2) % 3
			if self.ends ~= 2 then
				return
			end
		end
		local x1, y1, color = list:corner(i, 0)
		local x2, y2 = list:corner(i, 1)
		local x3, y3 = list:corner(i, 2)
		local x4, y4 = list:corner(i, 3)
		if (x1 + y1 + x2 + y2 + x3 + y3 + x4 + y4) * 0 ~= 0 then
			return
		end
		if name == "circle-end" then
			-- Across it from the first corner to the second, and along it from there to the third.
			local stroke = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 2
			self.map:line((x1 + x2) / 2, (y1 + y2) / 2, (x3 + x4) / 2, (y3 + y4) / 2, stroke, color)
		else
			self.map:quad(x1, y1, x2, y2, x3, y3, x4, y4, color)
		end
	end
end

-- Ends a frame's drawing, over an ambient color. The image stays as it is until finish.
function Lights.mix(self: Lights, ambient: any)
	self.map:write(ambient.r, ambient.g, ambient.b, ambient.a)
end

-- Puts it into the image.
function Lights.finish(self: Lights)
	local map = self.map
	local size, key = Vector2.new(map.columns, map.rows), map.columns * 65536 + map.rows
	local kept = self.images[key]
	if kept == nil then
		local ok, made = pcall(function()
			return AssetService:CreateEditableImage({ Size = size })
		end)
		kept = { image = if ok then made else nil }
		self.images[key] = kept
	end
	local image = kept.image
	if image ~= nil then
		if Trials.unwritten() then
			return
		end
		Trials.wrote(size)
		image:WritePixelsBuffer(Vector2.zero, size, map.pixels)
	end
end

-- The image, and the box it covers: its middle, its width and its height. Nil if there is none.
function Lights.shown(self: Lights): (any?, number, number, number, number)
	local map = self.map
	local width, height = map.columns * map.cell, map.rows * map.cell
	local kept = self.images[map.columns * 65536 + map.rows]
	return if kept ~= nil then kept.image else nil, map.x + width / 2, map.y + height / 2, width, height
end

function Lights.destroy(self: Lights)
	for _, kept in self.images do
		if kept.image ~= nil then
			kept.image:Destroy()
		end
	end
	table.clear(self.images)
end

return Lights
