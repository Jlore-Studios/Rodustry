--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/NinePatch.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- A 3x3 grid of texture regions. Any of the regions may be omitted. Padding may be set as a hint on how to inset content
-- on top of the ninepatch (by default the eight "edge" textures of the nine-patch define the padding). When drawn the
-- eight "edge" patches will not be scaled, only the interior patch will be scaled.
--
-- This class expects a "post-processed" nine-patch, and not a raw ".9.png" texture: the textures given to it should not
-- include the meta-data pixels that describe the layout. A TextureAtlas gives the splits of one (createPatch).
--
-- The translation: the constructors are one new, told apart by the first argument.
--   - new(texture or region, left, right, top, bottom): cuts it into nine patches, by pixels from each edge.
--   - new(texture or region, color?): a degenerate "nine" patch with only a center component.
--   - new(patches): from nine texture regions, a Luau array by the constants below plus 1, any of them nil. Upstream's
--     check that the array holds nine is a check that nothing is past the ninth.
--   - new(ninePatch, color?): a copy.
local Color = require("../Color")
local Draw = require("./Draw")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Texture = require("../Texture")
local TextureRegion = require("./TextureRegion")

local f32 = Num.f32

local NinePatch = {}
NinePatch.__index = NinePatch

export type NinePatch = any

-- Indices for the patches new takes.
NinePatch.TOP_LEFT = 0
NinePatch.TOP_CENTER = 1
NinePatch.TOP_RIGHT = 2
NinePatch.MIDDLE_LEFT = 3
NinePatch.MIDDLE_CENTER = 4
NinePatch.MIDDLE_RIGHT = 5
NinePatch.BOTTOM_LEFT = 6
NinePatch.BOTTOM_CENTER = 7
NinePatch.BOTTOM_RIGHT = 8

local tmpDrawColor = Color.new()

local function add(self: NinePatch, region: any, color: number, isStretchW: boolean, isStretchH: boolean): number
	if self.texture == nil then
		self.texture = region.texture
	elseif self.texture ~= region.texture then
		error("IllegalArgumentException: All regions must be from the same texture.", 4)
	end

	local texture = self.texture
	local u, v, u2, v2 = region.u, region.v2, region.u2, region.v

	-- Add half pixel offsets on stretchable dimensions to avoid color bleeding when linear filtering is used for the
	-- texture. This nudges the texture coordinate to the center of the texel where the neighboring pixel has 0%
	-- contribution in linear blending mode.
	local linear = Texture.TextureFilter.linear
	if texture:getMagFilter() == linear or texture:getMinFilter() == linear then
		if isStretchW then
			local halfTexelWidth = f32(0.5 / texture.width)
			u = f32(u + halfTexelWidth)
			u2 = f32(u2 - halfTexelWidth)
		end
		if isStretchH then
			local halfTexelHeight = f32(0.5 / texture.height)
			v = f32(v - halfTexelHeight)
			v2 = f32(v2 + halfTexelHeight)
		end
	end

	local vertices = self.vertices
	local mixColor = Color.clearFloatBits
	local idx = self.idx

	-- Each corner's x and y come at draw time.
	local function corner(at: number, cu: number, cv: number)
		vertices[at + 1], vertices[at + 2] = 0, 0
		vertices[at + 3] = color
		vertices[at + 4] = cu
		vertices[at + 5] = cv
		vertices[at + 6] = mixColor
	end
	corner(idx, u, v)
	corner(idx + 6, u, v2)
	corner(idx + 12, u2, v2)
	corner(idx + 18, u2, v)
	self.idx = idx + 24

	return idx
end

local function load(self: NinePatch, patches: { any })
	-- placeholder color, overwritten at draw time
	local color = Color.whiteFloatBits
	local patch: any

	patch = patches[NinePatch.BOTTOM_LEFT + 1]
	if patch ~= nil then
		self.bottomLeft = add(self, patch, color, false, false)
		self.leftWidth = math.max(self.leftWidth, patch.width)
		self.bottomHeight = math.max(self.bottomHeight, patch.height)
	end
	patch = patches[NinePatch.BOTTOM_CENTER + 1]
	if patch ~= nil then
		self.bottomCenter = add(self, patch, color, true, false)
		self.middleWidth = math.max(self.middleWidth, patch.width)
		self.bottomHeight = math.max(self.bottomHeight, patch.height)
	end
	patch = patches[NinePatch.BOTTOM_RIGHT + 1]
	if patch ~= nil then
		self.bottomRight = add(self, patch, color, false, false)
		self.rightWidth = math.max(self.rightWidth, patch.width)
		self.bottomHeight = math.max(self.bottomHeight, patch.height)
	end
	patch = patches[NinePatch.MIDDLE_LEFT + 1]
	if patch ~= nil then
		self.middleLeft = add(self, patch, color, false, true)
		self.leftWidth = math.max(self.leftWidth, patch.width)
		self.middleHeight = math.max(self.middleHeight, patch.height)
	end
	patch = patches[NinePatch.MIDDLE_CENTER + 1]
	if patch ~= nil then
		self.middleCenter = add(self, patch, color, true, true)
		self.middleWidth = math.max(self.middleWidth, patch.width)
		self.middleHeight = math.max(self.middleHeight, patch.height)
	end
	patch = patches[NinePatch.MIDDLE_RIGHT + 1]
	if patch ~= nil then
		self.middleRight = add(self, patch, color, false, true)
		self.rightWidth = math.max(self.rightWidth, patch.width)
		self.middleHeight = math.max(self.middleHeight, patch.height)
	end
	patch = patches[NinePatch.TOP_LEFT + 1]
	if patch ~= nil then
		self.topLeft = add(self, patch, color, false, false)
		self.leftWidth = math.max(self.leftWidth, patch.width)
		self.topHeight = math.max(self.topHeight, patch.height)
	end
	patch = patches[NinePatch.TOP_CENTER + 1]
	if patch ~= nil then
		self.topCenter = add(self, patch, color, true, false)
		self.middleWidth = math.max(self.middleWidth, patch.width)
		self.topHeight = math.max(self.topHeight, patch.height)
	end
	patch = patches[NinePatch.TOP_RIGHT + 1]
	if patch ~= nil then
		self.topRight = add(self, patch, color, false, false)
		self.rightWidth = math.max(self.rightWidth, patch.width)
		self.topHeight = math.max(self.topHeight, patch.height)
	end
end

local function construct(): NinePatch
	local self: any = setmetatable({}, NinePatch)
	self.color = Color.new(Color.white)
	self.texture = nil
	self.bottomLeft, self.bottomCenter, self.bottomRight = -1, -1, -1
	self.middleLeft, self.middleCenter, self.middleRight = -1, -1, -1
	self.topLeft, self.topCenter, self.topRight = -1, -1, -1
	self.leftWidth, self.rightWidth, self.middleWidth = 0, 0, 0
	self.middleHeight, self.topHeight, self.bottomHeight = 0, 0, 0
	self.vertices = {} :: { number }
	self.idx = 0
	self.padLeft, self.padRight, self.padTop, self.padBottom = -1, -1, -1, -1
	return self
end

-- The nine patches of a region, cut by pixels from each edge.
local function cut(region: any, left: number, right: number, top: number, bottom: number): { any }
	local middleWidth = region.width - left - right
	local middleHeight = region.height - top - bottom

	local patches: { any } = {}
	local function put(index: number, x: number, y: number, width: number, height: number)
		if width > 0 and height > 0 then
			patches[index + 1] = TextureRegion.new(region, x, y, width, height)
		end
	end
	put(NinePatch.TOP_LEFT, 0, 0, left, top)
	put(NinePatch.TOP_CENTER, left, 0, middleWidth, top)
	put(NinePatch.TOP_RIGHT, left + middleWidth, 0, right, top)
	put(NinePatch.MIDDLE_LEFT, 0, top, left, middleHeight)
	put(NinePatch.MIDDLE_CENTER, left, top, middleWidth, middleHeight)
	put(NinePatch.MIDDLE_RIGHT, left + middleWidth, top, right, middleHeight)
	put(NinePatch.BOTTOM_LEFT, 0, top + middleHeight, left, bottom)
	put(NinePatch.BOTTOM_CENTER, left, top + middleHeight, middleWidth, bottom)
	put(NinePatch.BOTTOM_RIGHT, left + middleWidth, top + middleHeight, right, bottom)

	local function move(from: number, to: number)
		patches[to + 1] = patches[from + 1]
		patches[from + 1] = nil
	end
	-- If split only vertical, move splits from right to center.
	if left == 0 and middleWidth == 0 then
		move(NinePatch.TOP_RIGHT, NinePatch.TOP_CENTER)
		move(NinePatch.MIDDLE_RIGHT, NinePatch.MIDDLE_CENTER)
		move(NinePatch.BOTTOM_RIGHT, NinePatch.BOTTOM_CENTER)
	end
	-- If split only horizontal, move splits from bottom to center.
	if top == 0 and middleHeight == 0 then
		move(NinePatch.BOTTOM_LEFT, NinePatch.MIDDLE_LEFT)
		move(NinePatch.BOTTOM_CENTER, NinePatch.MIDDLE_CENTER)
		move(NinePatch.BOTTOM_RIGHT, NinePatch.MIDDLE_RIGHT)
	end
	return patches
end

function NinePatch.new(from: any, a: any?, right: number?, top: number?, bottom: number?): NinePatch
	local self: any = construct()
	if NinePatch.instanceOf(from) then
		self.texture = from.texture

		self.topLeft = from.topLeft
		self.topCenter = from.topCenter
		self.topRight = from.topRight
		self.middleLeft = from.middleLeft
		self.middleCenter = from.middleCenter
		self.middleRight = from.middleRight
		self.bottomLeft = from.bottomLeft
		self.bottomCenter = from.bottomCenter
		self.bottomRight = from.bottomRight
		self.leftWidth = from.leftWidth
		self.rightWidth = from.rightWidth
		self.middleWidth = from.middleWidth
		self.middleHeight = from.middleHeight
		self.topHeight = from.topHeight
		self.bottomHeight = from.bottomHeight
		self.padLeft = from.padLeft
		self.padTop = from.padTop
		self.padBottom = from.padBottom
		self.padRight = from.padRight

		self.vertices = table.clone(from.vertices)
		self.idx = from.idx
		self.color:set(if a ~= nil then a else from.color)
		return self
	end
	if from == nil then
		error("IllegalArgumentException: region cannot be null.", 2)
	end
	if Texture.instanceOf(from) or TextureRegion.instanceOf(from) then
		local region = if Texture.instanceOf(from) then TextureRegion.new(from) else from
		if type(a) == "number" then
			load(self, cut(region, a, right :: number, top :: number, bottom :: number))
			return self
		end
		load(self, { [NinePatch.MIDDLE_CENTER + 1] = region })
		if a ~= nil then
			self:setColor(a)
		end
		return self
	end

	local patches = from :: { any }
	for index in patches do
		if type(index) ~= "number" or index > 9 then
			error("IllegalArgumentException: NinePatch needs nine TextureRegions", 2)
		end
	end
	load(self, patches)

	local function check(indices: { number }, dimension: string, size: number, side: string)
		for _, index in indices do
			local patch = patches[index + 1]
			if patch ~= nil and patch[dimension] ~= size then
				error(`ArcRuntimeException: {side} side patches must have the same {dimension}`, 3)
			end
		end
	end
	check({ NinePatch.TOP_LEFT, NinePatch.MIDDLE_LEFT, NinePatch.BOTTOM_LEFT }, "width", self:getLeftWidth(), "Left")
	check(
		{ NinePatch.TOP_RIGHT, NinePatch.MIDDLE_RIGHT, NinePatch.BOTTOM_RIGHT },
		"width",
		self:getRightWidth(),
		"Right"
	)
	check(
		{ NinePatch.BOTTOM_LEFT, NinePatch.BOTTOM_CENTER, NinePatch.BOTTOM_RIGHT },
		"height",
		self:getBottomHeight(),
		"Bottom"
	)
	check({ NinePatch.TOP_LEFT, NinePatch.TOP_CENTER, NinePatch.TOP_RIGHT }, "height", self:getTopHeight(), "Top")
	return self
end

-- Set the coordinates and color of a ninth of the patch.
local function set(self: NinePatch, idx: number, x: number, y: number, width: number, height: number, color: number)
	local fx2 = x + width
	local fy2 = y + height
	local vertices = self.vertices
	local mixColor = Color.clearFloatBits
	vertices[idx + 1], vertices[idx + 2], vertices[idx + 3], vertices[idx + 6] = x, y, color, mixColor
	vertices[idx + 7], vertices[idx + 8], vertices[idx + 9], vertices[idx + 12] = x, fy2, color, mixColor
	vertices[idx + 13], vertices[idx + 14], vertices[idx + 15], vertices[idx + 18] = fx2, fy2, color, mixColor
	vertices[idx + 19], vertices[idx + 20], vertices[idx + 21], vertices[idx + 24] = fx2, y, color, mixColor
end

local function prepareVertices(self: NinePatch, x: number, y: number, width: number, height: number)
	local centerColumnX = x + self.leftWidth
	local rightColumnX = x + width - self.rightWidth
	local middleRowY = y + self.bottomHeight
	local topRowY = y + height - self.topHeight
	local c = tmpDrawColor:set(self.color):mul(Draw.getColor()):toFloatBits()

	if self.bottomLeft ~= -1 then
		set(self, self.bottomLeft, x, y, centerColumnX - x, middleRowY - y, c)
	end
	if self.bottomCenter ~= -1 then
		set(self, self.bottomCenter, centerColumnX, y, rightColumnX - centerColumnX, middleRowY - y, c)
	end
	if self.bottomRight ~= -1 then
		set(self, self.bottomRight, rightColumnX, y, x + width - rightColumnX, middleRowY - y, c)
	end
	if self.middleLeft ~= -1 then
		set(self, self.middleLeft, x, middleRowY, centerColumnX - x, topRowY - middleRowY, c)
	end
	if self.middleCenter ~= -1 then
		set(self, self.middleCenter, centerColumnX, middleRowY, rightColumnX - centerColumnX, topRowY - middleRowY, c)
	end
	if self.middleRight ~= -1 then
		set(self, self.middleRight, rightColumnX, middleRowY, x + width - rightColumnX, topRowY - middleRowY, c)
	end
	if self.topLeft ~= -1 then
		set(self, self.topLeft, x, topRowY, centerColumnX - x, y + height - topRowY, c)
	end
	if self.topCenter ~= -1 then
		set(self, self.topCenter, centerColumnX, topRowY, rightColumnX - centerColumnX, y + height - topRowY, c)
	end
	if self.topRight ~= -1 then
		set(self, self.topRight, rightColumnX, topRowY, x + width - rightColumnX, y + height - topRowY, c)
	end
end

-- draw(x, y, width, height), and draw(x, y, originX, originY, width, height, scaleX, scaleY, rotation).
function NinePatch.draw(
	self: NinePatch,
	x: number,
	y: number,
	a: number,
	b: number,
	widthArg: number?,
	heightArg: number?,
	scaleX: number?,
	scaleY: number?,
	rotation: number?
)
	if widthArg == nil then
		prepareVertices(self, x, y, a, b)
		Draw.vert(self.texture, self.vertices, 0, self.idx)
		return
	end
	local originX, originY, width, height, sx, sy, rot =
		a, b, widthArg :: number, heightArg :: number, scaleX :: number, scaleY :: number, rotation :: number
	prepareVertices(self, x, y, width, height)
	local worldOriginX, worldOriginY = x + originX, y + originY
	local n = self.idx
	local vertices = self.vertices
	if rot ~= 0 then
		local cos, sin = Mathf.cosDeg(rot), Mathf.sinDeg(rot)
		for i = 0, n - 1, 6 do
			local vx, vy = (vertices[i + 1] - worldOriginX) * sx, (vertices[i + 2] - worldOriginY) * sy
			vertices[i + 1] = cos * vx - sin * vy + worldOriginX
			vertices[i + 2] = sin * vx + cos * vy + worldOriginY
		end
	elseif sx ~= 1 or sy ~= 1 then
		for i = 0, n - 1, 6 do
			vertices[i + 1] = (vertices[i + 1] - worldOriginX) * sx + worldOriginX
			vertices[i + 2] = (vertices[i + 2] - worldOriginY) * sy + worldOriginY
		end
	end
	Draw.vert(self.texture, vertices, 0, n)
end

function NinePatch.getColor(self: NinePatch): any
	return self.color
end

-- Copy given color. The color will be blended with the batch color, then combined with the texture colors at draw time.
-- Default is Color.white.
function NinePatch.setColor(self: NinePatch, color: any)
	self.color:set(color)
end

function NinePatch.getLeftWidth(self: NinePatch): number
	return self.leftWidth
end

-- Set the draw-time width of the three left edge patches.
function NinePatch.setLeftWidth(self: NinePatch, leftWidth: number)
	self.leftWidth = leftWidth
end

function NinePatch.getRightWidth(self: NinePatch): number
	return self.rightWidth
end

-- Set the draw-time width of the three right edge patches.
function NinePatch.setRightWidth(self: NinePatch, rightWidth: number)
	self.rightWidth = rightWidth
end

function NinePatch.getTopHeight(self: NinePatch): number
	return self.topHeight
end

-- Set the draw-time height of the three top edge patches.
function NinePatch.setTopHeight(self: NinePatch, topHeight: number)
	self.topHeight = topHeight
end

function NinePatch.getBottomHeight(self: NinePatch): number
	return self.bottomHeight
end

-- Set the draw-time height of the three bottom edge patches.
function NinePatch.setBottomHeight(self: NinePatch, bottomHeight: number)
	self.bottomHeight = bottomHeight
end

function NinePatch.getMiddleWidth(self: NinePatch): number
	return self.middleWidth
end

-- Set the width of the middle column of the patch. At render time, this is implicitly the requested render-width of the
-- entire nine patch, minus the left and right width. This value is only used for computing the default total width.
function NinePatch.setMiddleWidth(self: NinePatch, middleWidth: number)
	self.middleWidth = middleWidth
end

function NinePatch.getMiddleHeight(self: NinePatch): number
	return self.middleHeight
end

-- Set the height of the middle row of the patch. At render time, this is implicitly the requested render-height of the
-- entire nine patch, minus the top and bottom height. This value is only used for computing the default total height.
function NinePatch.setMiddleHeight(self: NinePatch, middleHeight: number)
	self.middleHeight = middleHeight
end

function NinePatch.getTotalWidth(self: NinePatch): number
	return f32(f32(self.leftWidth + self.middleWidth) + self.rightWidth)
end

function NinePatch.getTotalHeight(self: NinePatch): number
	return f32(f32(self.topHeight + self.middleHeight) + self.bottomHeight)
end

-- Set the padding for content inside this ninepatch. By default the padding is set to match the exterior of the
-- ninepatch, so the content should fit exactly within the middle patch.
function NinePatch.setPadding(self: NinePatch, left: number, right: number, top: number, bottom: number)
	self.padLeft = left
	self.padRight = right
	self.padTop = top
	self.padBottom = bottom
end

-- Returns the left padding if set, else returns getLeftWidth().
function NinePatch.getPadLeft(self: NinePatch): number
	if self.padLeft == -1 then
		return self:getLeftWidth()
	end
	return self.padLeft
end

-- See setPadding.
function NinePatch.setPadLeft(self: NinePatch, left: number)
	self.padLeft = left
end

-- Returns the right padding if set, else returns getRightWidth().
function NinePatch.getPadRight(self: NinePatch): number
	if self.padRight == -1 then
		return self:getRightWidth()
	end
	return self.padRight
end

-- See setPadding.
function NinePatch.setPadRight(self: NinePatch, right: number)
	self.padRight = right
end

-- Returns the top padding if set, else returns getTopHeight().
function NinePatch.getPadTop(self: NinePatch): number
	if self.padTop == -1 then
		return self:getTopHeight()
	end
	return self.padTop
end

-- See setPadding.
function NinePatch.setPadTop(self: NinePatch, top: number)
	self.padTop = top
end

-- Returns the bottom padding if set, else returns getBottomHeight().
function NinePatch.getPadBottom(self: NinePatch): number
	if self.padBottom == -1 then
		return self:getBottomHeight()
	end
	return self.padBottom
end

-- See setPadding.
function NinePatch.setPadBottom(self: NinePatch, bottom: number)
	self.padBottom = bottom
end

-- Multiplies the top/left/bottom/right sizes and padding by the specified amount.
function NinePatch.scale(self: NinePatch, scaleX: number, scaleY: number)
	self.leftWidth = f32(self.leftWidth * scaleX)
	self.rightWidth = f32(self.rightWidth * scaleX)
	self.topHeight = f32(self.topHeight * scaleY)
	self.bottomHeight = f32(self.bottomHeight * scaleY)
	self.middleWidth = f32(self.middleWidth * scaleX)
	self.middleHeight = f32(self.middleHeight * scaleY)
	if self.padLeft ~= -1 then
		self.padLeft = f32(self.padLeft * scaleX)
	end
	if self.padRight ~= -1 then
		self.padRight = f32(self.padRight * scaleX)
	end
	if self.padTop ~= -1 then
		self.padTop = f32(self.padTop * scaleY)
	end
	if self.padBottom ~= -1 then
		self.padBottom = f32(self.padBottom * scaleY)
	end
end

function NinePatch.getTexture(self: NinePatch): any
	return self.texture
end

-- Whether x is a NinePatch: its class, or a superclass of its class, is NinePatch.
function NinePatch.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == NinePatch then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return NinePatch
