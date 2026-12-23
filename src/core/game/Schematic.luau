--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Schematic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Stile's constructors are one, and it casts as Java's do.

-- A saved arrangement of blocks: each tile's block, place, config and rotation, and the schematic's tags and labels.
--
-- The translation:
-- - Stile(block, x, y, config, rotation) and Stile() are new(block?, x?, y?, config?, rotation?).
-- - Its size is the width and height fields, and name() and description() read its tags, as upstream's do.
local Blocks: any = require("../content/Blocks")
local CoreBlock = require("../world/blocks/storage/CoreBlock")
local ItemSeq = require("../type/ItemSeq")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local PowerGenerator = require("../world/blocks/power/PowerGenerator")
local Publishable = require("../type/Publishable")
local Seq = require("../arc/struct/Seq")
local Vars: any = require("../Vars")

local Schematic = {}
Schematic.__index = Schematic

local Stile = {}
Stile.__index = Stile
Schematic.Stile = Stile

export type Stile = typeof(setmetatable(
	{} :: { block: any, x: number, y: number, config: any, rotation: number },
	Stile
))

export type Schematic = typeof(setmetatable(
	{} :: {
		tiles: any,
		labels: any,
		tags: any,
		width: number,
		height: number,
		file: any?,
		mod: any?,
	},
	Schematic
))

function Schematic.new(tiles: any, tags: any, width: number, height: number): Schematic
	return setmetatable({
		tiles = tiles,
		-- These are used for the schematic tag UI.
		labels = Seq.new(),
		-- Internal meta tags.
		tags = tags,
		width = width,
		height = height,
		file = nil,
		-- Associated mod. If nil, no mod is associated with this schematic.
		mod = nil,
	}, Schematic)
end

function Schematic.powerProduction(self: Schematic): number
	return self.tiles:sumf(function(s: Stile): number
		return if PowerGenerator.instanceOf(s.block) then s.block:getDisplayedPowerProduction() else 0
	end)
end

function Schematic.powerConsumption(self: Schematic): number
	return self.tiles:sumf(function(s: Stile): number
		return if s.block.consPower ~= nil then s.block.consPower.usage else 0
	end)
end

function Schematic.requirements(self: Schematic): any
	local requirements = ItemSeq.new()

	for _, t in self.tiles do
		for _, stack in t.block.requirements do
			requirements:add(stack.item, stack.amount)
		end
	end

	return requirements
end

local function isCore(s: Stile): boolean
	return CoreBlock.instanceOf(s.block)
end

function Schematic.hasCore(self: Schematic): boolean
	return self.tiles:containsBoolf(isCore)
end

function Schematic.findCore(self: Schematic): any
	local tile = self.tiles:find(isCore)
	if tile == nil then
		error("IllegalArgumentException: Schematic is missing a core!", 2)
	end
	return tile.block
end

function Schematic.name(self: Schematic): string
	return self.tags:get("name", "unknown")
end

function Schematic.description(self: Schematic): string
	return self.tags:get("description", "")
end

function Schematic.save(self: Schematic)
	Vars.schematics:saveChanges(self)
end

function Schematic.getSteamID(self: Schematic): string?
	return self.tags:get("steamid")
end

function Schematic.addSteamID(self: Schematic, id: string)
	self.tags:put("steamid", id)
	self:save()
end

function Schematic.removeSteamID(self: Schematic)
	self.tags:remove("steamid")
	self:save()
end

function Schematic.steamTitle(self: Schematic): string
	return self:name()
end

function Schematic.steamDescription(self: Schematic): string
	return self:description()
end

function Schematic.steamTag(_self: Schematic): string
	return "schematic"
end

function Schematic.createSteamFolder(self: Schematic, id: string): any
	local directory = Vars.tmpDirectory:child("schematic_" .. id):child("schematic." .. Vars.schematicExtension);
	(self.file :: any):copyTo(directory)
	return directory
end

function Schematic.createSteamPreview(self: Schematic, id: string): any
	local preview = Vars.tmpDirectory:child("schematic_preview_" .. id .. ".png")
	Vars.schematics:savePreview(self, preview)
	return preview
end

Schematic.extraTags = Publishable.extraTags
Schematic.hasSteamID = Publishable.hasSteamID
Schematic.prePublish = Publishable.prePublish

function Schematic.compareTo(self: Schematic, schematic: Schematic): number
	return Obj.compareTo(self:name(), schematic:name())
end

-- With no arguments, as a pool makes one: air at the origin.
function Stile.new(block: any?, x: number?, y: number?, config: any?, rotation: number?): Stile
	return setmetatable({
		block = if block == nil and x == nil then Blocks.air else block,
		x = Num.int16(x or 0),
		y = Num.int16(y or 0),
		config = config,
		rotation = Num.int8(rotation or 0),
	}, Stile)
end

function Stile.set(self: Stile, other: Stile): Stile
	self.block = other.block
	self.x = other.x
	self.y = other.y
	self.config = other.config
	self.rotation = other.rotation
	return self
end

function Stile.copy(self: Stile): Stile
	return Stile.new(self.block, self.x, self.y, self.config, self.rotation)
end

return table.freeze(Schematic)
