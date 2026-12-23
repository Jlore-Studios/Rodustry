--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/ShortChunkSaveVersion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host may rest between tiles (Threads.rest).

-- Versions whose buildings and entities have chunks of 2-byte lengths (<= 9).
local Blocks = require("../../content/Blocks")
local EntityGroup = require("../../entities/EntityGroup")
local Groups = require("../../gen/Groups")
local SaveVersion = require("../SaveVersion")
local Threads = require("../../arc/util/Threads")
local Vars = require("../../Vars")

local band = bit32.band

local ShortChunkSaveVersion = setmetatable({}, SaveVersion)
ShortChunkSaveVersion.__index = ShortChunkSaveVersion

export type ShortChunkSaveVersion = any

function ShortChunkSaveVersion.construct(self: ShortChunkSaveVersion, version: number)
	SaveVersion.construct(self, version)
end

function ShortChunkSaveVersion.readWorldEntities(
	self: ShortChunkSaveVersion,
	stream: any,
	mapping: any,
	_saveState: any
)
	local amount = stream:readInt()
	for _ = 1, amount do
		self:readLegacyShortChunk(stream, function(in_: any, len: number)
			local typeid = in_:ub()
			if mapping[typeid] == nil then
				in_:skip(len - 1)
				return
			end

			local id = in_:i()

			local entity = mapping[typeid]()
			EntityGroup.checkNextId(id)
			entity.id = id
			entity:read(in_)
			entity:add()
		end)
	end

	local function afterReadAll(e: any)
		e:afterReadAll()
	end
	Groups.all:each(afterReadAll)
	Groups.unit:each(afterReadAll)
	Groups.build:each(afterReadAll)
end

function ShortChunkSaveVersion.readMap(self: ShortChunkSaveVersion, stream: any, saveState: any)
	local context = saveState.context
	local content: any = Vars.content

	SaveVersion.readTiles(stream, context, function(width: number, height: number)
		local i = 0
		while i < width * height do
			Threads.rest()
			local block = content:block(stream:readShort())
			local tile = context.tile(i)
			if block == nil then
				block = Blocks.air
			end
			local isCenter = true
			local packedCheck = stream:readByte()
			local hadEntity = band(packedCheck, 1) ~= 0
			-- old data format (bit 2): 1 byte only if no building is present
			-- new data format (bit 3): 7 bytes (3x block-specific bytes + 1x 4-byte extra data int)
			local hadDataOld, hadDataNew = band(packedCheck, 2) ~= 0, band(packedCheck, 4) ~= 0

			local data, floorData, overlayData = 0, 0, 0
			local extraData = 0

			if hadDataNew then
				data = stream:readByte()
				floorData = stream:readByte()
				overlayData = stream:readByte()
				extraData = stream:readInt()
			end

			if hadEntity then
				isCenter = stream:readBoolean()
			end

			-- set block only if this is the center; otherwise, it's handled elsewhere
			if isCenter then
				tile:setBlock(block)
				if tile.build ~= nil then
					if not saveState.preview then
						saveState.allBuildings:add(tile.build)
					end
					tile.build.enabled = true
				end
			end

			-- must be assigned after setBlock, because that can reset data
			if hadDataNew then
				tile.data = data
				tile.floorData = floorData
				tile.overlayData = overlayData
				tile.extraData = extraData
				context.onReadTileData()
			end

			if hadEntity then
				if isCenter then -- only read entity for center blocks
					if block:hasBuilding() then
						local ok, err = pcall(self.readLegacyShortChunk, self, stream, function(in_: any, _len: number)
							local revision = in_:b()
							tile.build:readAll(in_, revision)
						end)
						if not ok then
							SaveVersion.blockError(block, err)
						end
					else
						-- skip the entity region, as the entity and its IO code are now gone
						self:skipLegacyShortChunk(stream)
					end

					context.onReadBuilding()
				end
			elseif hadDataOld or hadDataNew then -- never read consecutive blocks if there's any kind of data
				if hadDataOld then
					tile:setBlock(block)
					-- the old data format was only read in the case where there is no building, and only contained a
					-- single byte
					tile.data = stream:readByte()
				end
			else
				local consecutives = stream:readUnsignedByte()

				for j = i + 1, i + consecutives do
					context.tile(j):setBlock(block)
				end

				i += consecutives
			end
			i += 1
		end
	end)
end

return ShortChunkSaveVersion
