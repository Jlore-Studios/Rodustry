--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/legacy/LegacyUnitFactory.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, replacement and removeSelf; no building.

-- An old unit factory, kept as a LegacyBlock so a save that holds one
-- still loads: on load it puts its replacement in its own place instead
-- of only vanishing, keeping the old building's rotation (air by
-- default; the content factories name the air and ground factories).
--
-- The translation: replacement reads Blocks.air at construction,
-- upstream's field initializer: a hand-made factory from before a
-- content build has none, as CoreBlock's unitType reads UnitTypes the
-- same way.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LegacyUnitFactoryBuild, upstream's inner class,
--     comes with the buildings, and with it its read, which takes the
--     saved build time (and, at revision 0, the spawn count) only to
--     discard it. removeSelf is live over the tile, whose setBlock
--     errors until Vars.world lands, as every tile write does.
local Blocks = require("../../../content/Blocks")
local Building: any = require("../../../entities/Building")
local LegacyBlock = require("./LegacyBlock")

local LegacyUnitFactory = setmetatable({}, LegacyBlock)
LegacyUnitFactory.__index = LegacyUnitFactory

export type LegacyUnitFactory = any

function LegacyUnitFactory.construct(self: LegacyUnitFactory, name: string)
	LegacyBlock.construct(self, name)
	self.replacement = Blocks.air

	self.update = true
	self.hasPower = true
	self.hasItems = true
	self.solid = false
end

function LegacyUnitFactory.new(name: string): LegacyUnitFactory
	local self = setmetatable({}, LegacyUnitFactory)
	LegacyUnitFactory.construct(self, name)
	return self
end

function LegacyUnitFactory.removeSelf(self: LegacyUnitFactory, tile: any)
	local rot = if tile.build == nil then 0 else tile.build.rotation
	tile:setBlock(self.replacement, tile:team(), rot)
end

-- Java's LegacyUnitFactory.LegacyUnitFactoryBuild.
local LegacyUnitFactoryBuild: any = setmetatable({}, Building)
LegacyUnitFactoryBuild.__index = LegacyUnitFactoryBuild
LegacyUnitFactory.LegacyUnitFactoryBuild = LegacyUnitFactoryBuild
LegacyUnitFactory.buildClass = LegacyUnitFactoryBuild

function LegacyUnitFactoryBuild.construct(self: any, block: any)
	Building.construct(self, block)
end

function LegacyUnitFactoryBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	--build time
	read:f()

	if revision == 0 then
		--spawn count
		read:i()
	end
end

-- Whether x is a LegacyUnitFactory: its class, or a superclass of its class, is LegacyUnitFactory.
function LegacyUnitFactory.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LegacyUnitFactory then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LegacyUnitFactory
