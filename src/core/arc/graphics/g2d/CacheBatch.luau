--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/CacheBatch.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: it draws into a list to keep, where upstream has a SpriteCache.

-- A batch that keeps what is drawn, in the order it is drawn: cache is the draw list it goes to. Layers, blending and
-- mix colors do nothing, as upstream's SpriteCache has none.
local Batch = require("./Batch")

local CacheBatch = setmetatable({}, Batch)
CacheBatch.__index = CacheBatch

export type CacheBatch = any

function CacheBatch.new(cache: any): CacheBatch
	local self: any = setmetatable({}, CacheBatch)
	Batch.construct(self)
	self.cache = cache
	self.tmpVertices = table.create(20, 0)
	return self
end

function CacheBatch.flush(_self: CacheBatch)
	-- does nothing, since flushing like this isn't needed
end

-- Upstream's would draw the whole cache with it. Nothing that is cached sets one.
function CacheBatch.setShader(_self: CacheBatch, _shader: any?, _apply: boolean?)
	error("CacheBatch: not yet ported (a shader for a cache)", 2)
end

function CacheBatch.drawVertices(
	self: CacheBatch,
	texture: any,
	spriteVertices: { number },
	offset: number,
	count: number
)
	local vertices = self.tmpVertices
	for first = offset, offset + count - 1, 24 do
		for corner = 0, 3 do
			local index, dest = first + corner * 6, corner * 5
			for i = 1, 5 do
				vertices[dest + i] = spriteVertices[index + i]
			end
		end
		self.cache:drawVertices(texture, vertices, 0, 20)
	end
end

function CacheBatch.draw(
	self: CacheBatch,
	region: any,
	x: number,
	y: number,
	originX: number,
	originY: number,
	width: number,
	height: number,
	rotation: number
)
	local cache = self.cache
	cache.colorPacked = self.colorPacked
	cache:draw(region, x, y, originX, originY, width, height, rotation)
end

return CacheBatch
