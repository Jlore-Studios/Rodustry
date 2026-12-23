--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/OreBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no bundle; constructors are construct(self, a, ore?).

-- An ore: an overlay that drills mine its item from.
--
-- The translation: OreBlock(name, ore), OreBlock(ore) (named "ore-" and the item's name) and OreBlock(name), "for mod
-- use only", are construct(self, a, ore?), told apart by their arguments: a name and an item, an item, or a name.
--
-- Partial (port/status.json): the bundle isn't ported: a wall ore's
-- name reads "???wallore???" for the word Core.bundle.get("wallore") gives, as Java's does with no bundle loaded
-- (which the content dump shows); text comes with the UI.
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local MultiPacker = require("../../../graphics/MultiPacker")
local Num = require("../../../java/Num")
local OverlayFloor = require("./OverlayFloor")
local Vars = require("../../../Vars")

local OreBlock = setmetatable({}, OverlayFloor)
OreBlock.__index = OreBlock

export type OreBlock = any

-- Core.bundle.get(key) with no bundle loaded: I18NBundle's text for a missing key.
local function bundleGet(key: string): string
	return "???" .. key .. "???"
end

-- OreBlock(name, ore), OreBlock(ore) and OreBlock(name).
function OreBlock.construct(self: OreBlock, a: any, b: any?)
	local name: string, ore: any = a, b
	if type(a) ~= "string" then
		name, ore = "ore-" .. a.name, a
	end
	OverlayFloor.construct(self, name)
	if ore ~= nil then
		self.localizedName = ore.localizedName
		self.itemDrop = ore
		self.variants = 3
		self.mapColor:set(ore.color)
		self.useColor = true
	else
		self.useColor = true
		self.variants = 3
	end
end

function OreBlock.new(a: any, b: any?): OreBlock
	local self = setmetatable({}, OreBlock)
	OreBlock.construct(self, a, b)
	return self
end

function OreBlock.setup(self: OreBlock, ore: any)
	self.localizedName = ore.localizedName .. (if self.wallOre then " " .. bundleGet("wallore") else "")
	self.itemDrop = ore
	self.mapColor:set(ore.color)
end

function OreBlock.createIcons(self: OreBlock, packer: any)
	for i = 1, self.variants do
		-- use name (e.g. "ore-copper1"), fallback to "copper1" as per the old naming system
		local shadow = packer:get(if Core.atlas:has(self.name .. i) then self.name .. i else self.itemDrop.name .. i)

		local image = shadow:crop()

		local offset = Num.idiv(image.width, Vars.tilesize) - 1
		local shadowColor = Color.rgba8888(0, 0, 0, Num.f32(0.3))

		for x = 0, image.width - 1 do
			for y = offset, image.height - 1 do
				if shadow:getA(x, y) == 0 and shadow:getA(x, y - offset) ~= 0 then
					image:setRaw(x, y, shadowColor)
				end
			end
		end

		packer:add(MultiPacker.PageType.environment, self.name .. i, image)

		if i == 1 then
			packer:add(MultiPacker.PageType.main, `block-{self.name}-full`, image)
		end

		image:dispose()
	end
end

function OreBlock.init(self: OreBlock)
	OverlayFloor.init(self)

	if self.itemDrop ~= nil then
		self:setup(self.itemDrop)
	else
		error(`IllegalArgumentException: {self.name} must have an item drop!`, 2)
	end
end

function OreBlock.getDisplayName(self: OreBlock, _tile: any): string
	return self.itemDrop.localizedName
end

-- Whether x is an OreBlock: its class, or a superclass of its class, is OreBlock.
function OreBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == OreBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return OreBlock
