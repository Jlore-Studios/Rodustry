--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/LightBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, the color config and minimapColor; no building or drawing.

-- A lamp: it burns power to throw light in a color the player (or a processor) picks, held
-- as the building's int config.
--
-- The translation: Integer.class, the config key, is Block.INTEGER (Block's header), and
-- the handler is upstream's assignment, live on anything holding a color field.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LightBuild, upstream's inner class, comes with the buildings.
--   - Rendering: drawPlace; changePlacementPath, which is Placement's. The top region
--     stays nil, as every block's does.
local Block = require("../../Block")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")

local f32 = Num.f32

local LightBlock = setmetatable({}, Block)
LightBlock.__index = LightBlock

export type LightBlock = any

local function notPorted(what: string): never
	error(`LightBlock: not yet ported ({what})`, 3)
end

function LightBlock.construct(self: LightBlock, name: string)
	Block.construct(self, name)
	self.brightness = f32(0.9)
	self.radius = 200
	self.topRegion = nil

	self.hasPower = true
	self.update = true
	self.configurable = true
	self.saveConfig = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.swapDiagonalPlacement = true

	self:config(Block.INTEGER, function(tile: any, value: any)
		tile.color = value
	end)
end

function LightBlock.new(name: string): LightBlock
	local self = setmetatable({}, LightBlock)
	LightBlock.construct(self, name)
	return self
end

function LightBlock.init(self: LightBlock)
	self.lightRadius = f32(self.radius * f32(2.5))
	self.lightClipSize = Num.max(self.lightClipSize, f32(self.lightRadius * 3))
	self.emitLight = true

	Block.init(self)
end

function LightBlock.drawPlace(_self: LightBlock, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function LightBlock.changePlacementPath(_self: LightBlock, _points: any, _rotation: number)
	notPorted("Placement")
end

function LightBlock.minimapColor(_self: LightBlock, tile: any): number
	local build = tile.build
	--make sure A is 255
	return if build == nil then 0 else Num.int32(bit32.bor(build.color, 0xff))
end

-- Whether x is a LightBlock: its class, or a superclass of its class, is LightBlock.
function LightBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LightBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LightBlock
