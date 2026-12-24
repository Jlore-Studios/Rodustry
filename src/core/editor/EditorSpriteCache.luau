--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/EditorSpriteCache.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a draw list to keep, where upstream has a mesh.

-- Sprites that are drawn once and kept: a chunk of the editor's buildings and props.
--
-- render() draws them with the step { name = "list", list, disposed } (DrawList.CALL), which is the cache itself: in world
-- units, where the step is. What only Gl needs is left out: positions packed to 16 bits, and with them the size they are
-- packed by, the shared indices, and the shader.
local Core = require("../arc/Core")

local EditorSpriteCache = {}
EditorSpriteCache.__index = EditorSpriteCache

export type EditorSpriteCache = any

-- sheet: what the step says it takes the place of, for a host that bakes it.
function EditorSpriteCache.new(sheet: string?): EditorSpriteCache
	return setmetatable({
		name = "list",
		list = Core.batch:newList(),
		sheet = sheet,
		-- The box that the sprites are in, one with a turn being square: left, bottom, right and top.
		area = { math.huge, math.huge, -math.huge, -math.huge },
		disposed = false,
		built = false,
	}, EditorSpriteCache)
end

-- Whether nothing was added to the cache.
function EditorSpriteCache.isEmpty(self: EditorSpriteCache): boolean
	return self.list.count == 0
end

-- Makes this cache one that can be rendered. Use after calling draw.
function EditorSpriteCache.build(self: EditorSpriteCache)
	self.built = true
	self.list = self.list:seal()
end

-- Adds the specified region to the cache.
function EditorSpriteCache.draw(
	self: EditorSpriteCache,
	region: any,
	x: number,
	y: number,
	originX: number,
	originY: number,
	width: number,
	height: number,
	rotation: number,
	colorPacked: number
)
	if self.built then
		error("IllegalStateException: This cache is already built. Call #clear() before drawing new sprites.", 2)
	end
	self.list.colorPacked = colorPacked
	self.list:draw(region, x, y, originX, originY, width, height, rotation)
	local area = self.area
	area[1], area[2] = math.min(area[1], x), math.min(area[2], y)
	area[3], area[4] = math.max(area[3], x + width), math.max(area[4], y + height)
end

-- Renders what is kept. The projection must already be the view's.
function EditorSpriteCache.render(self: EditorSpriteCache)
	if not self.built then
		error("IllegalStateException: Cache is empty, call build() first.", 2)
	end
	Core.batch:call(self)
end

function EditorSpriteCache.dispose(self: EditorSpriteCache)
	self.built = false
	self.disposed = true
end

return EditorSpriteCache
