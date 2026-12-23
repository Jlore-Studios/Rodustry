--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/LegacySaveVersion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The versions of the old campaign (<= 3): no team or entity data that is kept, and a building's fields in their old form.
local Blocks = require("../../content/Blocks")
local LegacyRegionSaveVersion = require("./LegacyRegionSaveVersion")
local Pack = require("../../arc/util/Pack")
local SaveVersion = require("../SaveVersion")
local Team = require("../../game/Team")
local Vars = require("../../Vars")

local LegacySaveVersion = setmetatable({}, LegacyRegionSaveVersion)
LegacySaveVersion.__index = LegacySaveVersion

export type LegacySaveVersion = any

function LegacySaveVersion.construct(self: LegacySaveVersion, version: number)
	LegacyRegionSaveVersion.construct(self, version)
end

function LegacySaveVersion.readMap(self: LegacySaveVersion, stream: any, saveState: any)
	local context = saveState.context
	local content: any = Vars.content

	SaveVersion.readTiles(stream, context, function(width: number, height: number)
		local i = 0
		while i < width * height do
			local block = content:block(stream:readShort())
			local tile = context.tile(i)
			if block == nil then
				block = Blocks.air
			end

			-- occupied by multiblock part
			local occupied = tile.build ~= nil
				and not tile:isCenter()
				and (tile.build.block == block or block == Blocks.air)

			-- do not override occupied cells
			if not occupied then
				tile:setBlock(block)
				if tile.build ~= nil then
					if not saveState.preview then
						saveState.allBuildings:add(tile.build)
					end
					tile.build.enabled = true
				end
			end

			if block:hasBuilding() then
				local ok, err = pcall(self.readLegacyShortChunk, self, stream, function(in_: any, _len: number)
					local version = in_:b()
					-- legacy impl of Building#read()
					tile.build.health = stream:readUnsignedShort()
					local packedrot = stream:readByte()
					local team = if Pack.leftByte(packedrot) == 8 then stream:readByte() else Pack.leftByte(packedrot)
					local rotation = Pack.rightByte(packedrot)

					tile:setTeam(Team.get(team))
					tile.build.rotation = rotation

					if tile.build.items ~= nil then
						tile.build.items:read(in_, true)
					end
					if tile.build.power ~= nil then
						tile.build.power:read(in_, true)
					end
					if tile.build.liquids ~= nil then
						tile.build.liquids:read(in_, true)
					end
					-- skip cons.valid boolean, it's not very important here
					stream:readByte()

					-- read only from subclasses!
					tile.build:read(in_, version)
				end)
				if not ok then
					SaveVersion.blockError(block, err)
				end

				context.onReadBuilding()
			else
				local consecutives = stream:readUnsignedByte()

				-- air is a waste of time and may mess up multiblocks
				if block ~= Blocks.air then
					for j = i + 1, i + consecutives do
						context.tile(j):setBlock(block)
					end
				end

				i += consecutives
			end
			i += 1
		end
	end)
end

function LegacySaveVersion.readLegacyEntities(self: LegacySaveVersion, stream: any)
	local groups = stream:readByte()

	for _ = 1, groups do
		local amount = stream:readInt()
		for _ = 1, amount do
			-- simply skip all the entities
			self:skipLegacyShortChunk(stream)
		end
	end
end

return LegacySaveVersion
