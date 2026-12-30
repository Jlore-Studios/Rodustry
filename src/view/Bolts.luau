--!strict
-- Rodustry: original file (GPL-3.0).
-- A bullet's two sprites as one. Upstream draws a bullet as its back in one color and its front over that in another (BasicBulletType.draw), in one
-- place, at one size and turned alike. Neither color changes as it flies. So for each type the two are painted into one image, in those colors, and
-- drawn as one sprite wherever the bullet drew both. Nothing else about it is another: where it is, its size, what it is mixed with, its trail, its light.
--
--   bolts:of(type)      what BasicBulletType.joined answers: the region that has both, or nil, and then it draws the two
--
-- It is painted once a type was drawn WORTH times, beside the frames. A type whose colors or sprites were changed since is painted anew, as are all
-- once there are other sprites. A type whose two sprites aren't of one size keeps both, and where a host can't read a sprite's pixels, or make an image, all do.
local Threads = require("../core/arc/util/Threads") :: any

local floor = math.floor
local readu8, writeu8 = buffer.readu8, buffer.writeu8

local Bolts = {}
Bolts.__index = Bolts

-- Whether there are any, to compare.
Bolts.on = true

-- How often a type is drawn before it is painted, and what that may take of each frame, in seconds, where a host has no better measure.
local WORTH, SHARE = 40, 0.001
-- And how often it is drawn before its sprites are asked for again, if they weren't there.
local LATER = 5000
-- How many types have one at most: a pack's with a color for each bullet would have no end.
Bolts.MOST = 200

-- Sheets.Pixels and Sheets.Read, Bursts.Make.
type Pixels = { data: buffer, width: number, height: number }
export type Read = (region: any, ready: (pixels: Pixels?) -> ()) -> ()
export type Make = (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> ()

type Bolt = {
	-- What it was painted from.
	back: any,
	front: any,
	backColor: number,
	frontColor: number,
	drawn: number,
	region: any,
}

export type Bolts = typeof(setmetatable({} :: { read: Read, make: Make, bolts: { [any]: Bolt }, count: number }, Bolts))

function Bolts.new(read: Read, make: Make): Bolts
	return setmetatable(
		{ read = read, make = make, bolts = setmetatable({}, { __mode = "k" }) :: any, count = 0 },
		Bolts
	)
end

-- Paints the front over the back, each times its color (arc's, of 0 to 1), as OpenGL mixes them. The two are of one size.
function Bolts.paint(back: Pixels, backColor: any, front: Pixels, frontColor: any): Pixels
	local wide, high = back.width, back.height
	local under, over = back.data, front.data
	local data = buffer.create(wide * high * 4)
	for row = 0, high - 1 do
		for at = row * wide * 4, (row + 1) * wide * 4 - 4, 4 do
			local top = readu8(over, at + 3) / 255 * frontColor.a
			local rest = readu8(under, at + 3) / 255 * backColor.a * (1 - top)
			local all = top + rest
			if all > 0 then
				-- Each one's part of the color.
				local one, two = rest / all, top / all
				local r = readu8(under, at) * backColor.r * one + readu8(over, at) * frontColor.r * two
				local g = readu8(under, at + 1) * backColor.g * one + readu8(over, at + 1) * frontColor.g * two
				local b = readu8(under, at + 2) * backColor.b * one + readu8(over, at + 2) * frontColor.b * two
				writeu8(data, at, floor(r + 0.5))
				writeu8(data, at + 1, floor(g + 0.5))
				writeu8(data, at + 2, floor(b + 0.5))
				writeu8(data, at + 3, floor(all * 255 + 0.5))
			else
				-- What is clear has the back's color, for its edge to be mixed with.
				writeu8(data, at, floor(backColor.r * 255 + 0.5))
				writeu8(data, at + 1, floor(backColor.g * 255 + 0.5))
				writeu8(data, at + 2, floor(backColor.b * 255 + 0.5))
			end
		end
		Threads.rest()
	end
	return { data = data, width = wide, height = high }
end

local function bake(self: Bolts, bolt: Bolt, backColor: any, frontColor: any)
	local function paint(back: Pixels, front: Pixels)
		local both = Bolts.paint(back, backColor, front, frontColor)
		local texture = { name = "\0bolt", width = both.width, height = both.height, object = nil :: any }
		self.make(both.width, both.height, both.data, function(object: any)
			texture.object = object
			bolt.region = { texture = texture, u = 0, v = 0, u2 = 1, v2 = 1 }
		end)
	end
	self.read(bolt.back, function(back: Pixels?)
		self.read(bolt.front, function(front: Pixels?)
			if back == nil or front == nil then
				-- Its sprites may come yet.
				bolt.drawn = -LATER
				self.count -= 1
				return
			elseif back.width ~= front.width or back.height ~= front.height then
				-- One of them would be blurred.
				return
			end
			Threads.beside(
				function()
					paint(back :: Pixels, front :: Pixels)
				end,
				SHARE,
				function(): number
					return WORTH
				end
			)
		end)
	end)
end

function Bolts.of(self: Bolts, kind: any): any
	if not Bolts.on then
		return nil
	end
	local back, front = kind.backRegion, kind.frontRegion
	local backColor, frontColor = kind.backColor, kind.frontColor
	local under, over = backColor:toFloatBits(), frontColor:toFloatBits()
	local bolt = self.bolts[kind]
	if
		bolt == nil
		or bolt.back ~= back
		or bolt.front ~= front
		or bolt.backColor ~= under
		or bolt.frontColor ~= over
	then
		if self.count >= Bolts.MOST then
			return nil
		end
		bolt = { back = back, front = front, backColor = under, frontColor = over, drawn = 0, region = nil }
		self.bolts[kind] = bolt
	end
	local region = bolt.region
	if region ~= nil then
		return region
	end
	bolt.drawn += 1
	if bolt.drawn == WORTH then
		self.count += 1
		bake(self, bolt, backColor:cpy(), frontColor:cpy())
	end
	return nil
end

return Bolts
