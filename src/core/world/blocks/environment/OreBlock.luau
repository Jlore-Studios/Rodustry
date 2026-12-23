--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/OreBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no icons; no bundle; constructors are construct(self, a, ore?).

-- An ore: an overlay that drills mine its item from.
--
-- The translation: OreBlock(name, ore), OreBlock(ore) (named "ore-" and the item's name) and OreBlock(name), "for mod
-- use only", are construct(self, a, ore?), told apart by their arguments: a name and an item, an item, or a name.
--
-- Partial (port/status.json): createIcons (rendering) errors "not yet ported". The bundle isn't ported: a wall ore's
-- name reads "???wallore???" for the word Core.bundle.get("wallore") gives, as Java's does with no bundle loaded
-- (which the content dump shows); text comes with the UI.
local OverlayFloor = require("./OverlayFloor")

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

function OreBlock.createIcons(_self: OreBlock, _packer: any)
	error("OreBlock: not yet ported (rendering)", 2)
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
