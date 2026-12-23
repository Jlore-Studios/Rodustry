--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/CacheLayer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing; init() starts all over.

-- The layers static blocks are cached and drawn on, each a shared instance with an id: CacheLayer.all holds them by id,
-- from 1. Vars.init() calls init(), which makes the default ones (CacheLayer.normal, CacheLayer.walls, ...).
--
-- The translation:
-- - add(CacheLayer... layers) and add(int index, CacheLayer layer) are one add, told apart by its first argument: a
--   Luau array of layers, or an index (Java's, from 0). addLast takes a Luau array.
-- - end() is end_ (a Luau keyword).
-- - init() empties all before it adds the default layers. Java's would add a second set after the first, which a game
--   never sees (Vars.init runs once); here a process can set up a game more than once (each spec does).
--
-- Partial (port/status.json): a ShaderLayer's begin and end_, which draw through the renderer, error "not yet ported".
-- CacheLayer's own are empty, as upstream's are.
local Mathf = require("../arc/math/Mathf")
local Shaders = require("./Shaders")

local CacheLayer = {}
CacheLayer.__index = CacheLayer

export type CacheLayer = any

-- Every layer, by id from 1.
CacheLayer.all = {} :: { CacheLayer }

function CacheLayer.construct(self: CacheLayer)
	self.id = 0
	self.liquid = false
end

function CacheLayer.new(): CacheLayer
	local self = setmetatable({}, CacheLayer)
	CacheLayer.construct(self)
	return self
end

-- add(layers): registers cache layers that will render before the 'normal' layer. add(index, layer): adds a cache
-- layer at a certain position; all layers >= this index are shifted upwards.
function CacheLayer.add(a: any, b: CacheLayer?)
	if type(a) == "table" then
		for _, layer in a do
			-- 7 = 'normal' index
			CacheLayer.add(7, layer)
		end
		return
	end
	local index = Mathf.clampInt(a, 0, #CacheLayer.all - 1)

	local prev = CacheLayer.all
	local all = table.create(#prev + 1)
	table.move(prev, 1, index, 1, all)
	table.move(prev, index + 1, #prev, index + 2, all)

	all[index + 1] = b
	CacheLayer.all = all

	for i = 1, #all do
		all[i].id = i - 1
	end
end

-- Register CacheLayers at the end of the array. This will render over "normal" tiles. This is likely not the method
-- you want to use.
function CacheLayer.addLast(layers: { CacheLayer })
	local prev = CacheLayer.all
	-- reallocate the array and copy everything over; performance matters very little here anyway
	local all = table.create(#prev + #layers)
	table.move(prev, 1, #prev, 1, all)
	table.move(layers, 1, #layers, #prev + 1, all)
	CacheLayer.all = all

	for i = 1, #all do
		all[i].id = i - 1
	end
end

-- Makes the default layers, as Java's static initializers do: content loading reads them off the module.
local function makeDefaults()
	local ShaderLayer = CacheLayer.ShaderLayer
	CacheLayer.water = ShaderLayer.new(Shaders.water)
	CacheLayer.mud = ShaderLayer.new(Shaders.mud)
	CacheLayer.tar = ShaderLayer.new(Shaders.tar)
	CacheLayer.slag = ShaderLayer.new(Shaders.slag)
	CacheLayer.arkycite = ShaderLayer.new(Shaders.arkycite)
	CacheLayer.cryofluid = ShaderLayer.new(Shaders.cryofluid)
	CacheLayer.space = ShaderLayer.new(Shaders.space, false)
	CacheLayer.normal = CacheLayer.new()
	CacheLayer.walls = CacheLayer.new()
	CacheLayer.addLast({
		CacheLayer.water,
		CacheLayer.mud,
		CacheLayer.tar,
		CacheLayer.slag,
		CacheLayer.arkycite,
		CacheLayer.cryofluid,
		CacheLayer.space,
		CacheLayer.normal,
		CacheLayer.walls,
	})
end

-- Loads default cache layers.
function CacheLayer.init()
	CacheLayer.all = {}
	makeDefaults()
end

-- Called before the cache layer begins rendering. Begin FBOs here.
function CacheLayer.begin(_self: CacheLayer) end

-- Called after the cache layer ends rendering. Blit FBOs here.
function CacheLayer.end_(_self: CacheLayer) end

-- A layer drawn through a shader: the liquids' and space's.
local ShaderLayer = setmetatable({}, CacheLayer)
ShaderLayer.__index = ShaderLayer
CacheLayer.ShaderLayer = ShaderLayer

-- ShaderLayer(shader) and ShaderLayer(shader, liquid), liquid defaulting to true.
function ShaderLayer.construct(self: CacheLayer, shader: any?, liquid: boolean?)
	CacheLayer.construct(self)
	self.shader = shader
	self.liquid = liquid ~= false
end

function ShaderLayer.new(shader: any?, liquid: boolean?): CacheLayer
	local self = setmetatable({}, ShaderLayer)
	ShaderLayer.construct(self, shader, liquid)
	return self
end

-- Vars holds the renderer: it is required on first use (CLAUDE.md, rule 3).
local vars: any

local function renderer(): any
	if vars == nil then
		vars = (require :: any)("../Vars")
	end
	return vars.renderer
end

function ShaderLayer.begin(_self: CacheLayer)
	local r = renderer()
	if not r.animateWater then
		return
	end

	r.effectBuffer:begin(Color.clear)
	r.blocks.floor:beginDraw()
end

function ShaderLayer.end_(self: CacheLayer)
	local r = renderer()
	if not r.animateWater then
		return
	end

	r.effectBuffer:end_()
	r.effectBuffer:blit(self.shader)
	r.blocks.floor:beginDraw()
end

makeDefaults()

return CacheLayer
