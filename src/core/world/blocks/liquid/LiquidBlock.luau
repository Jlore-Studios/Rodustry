--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, icons and building; no drawing.

-- A block that holds liquid and shows it between a bottom and a top region: upstream's
-- base for everything in this package that isn't a bridge.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: drawTiledFrames reads the fluid frames, which stay unported. The
--     regions stay nil, and icons hands them back unset.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")

local LiquidBlock = setmetatable({}, Block)
LiquidBlock.__index = LiquidBlock

export type LiquidBlock = any

local function notPorted(what: string): never
	error(`LiquidBlock: not yet ported ({what})`, 3)
end

function LiquidBlock.construct(self: LiquidBlock, name: string)
	Block.construct(self, name)
	self.liquidRegion = nil
	self.topRegion = nil
	self.bottomRegion = nil

	self.update = true
	self.solid = true
	self.hasLiquids = true
	self.group = BlockGroup.liquids
	self.outputsLiquid = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space, Env.underwater))
end

function LiquidBlock.new(name: string): LiquidBlock
	local self = setmetatable({}, LiquidBlock)
	LiquidBlock.construct(self, name)
	return self
end

function LiquidBlock.icons(self: LiquidBlock): { any }
	return { self.bottomRegion, self.topRegion }
end

-- Upstream's two statics are one here (the short one's padding fills the four pads);
-- both read the fluid frames to draw.
function LiquidBlock.drawTiledFrames(
	_size: number,
	_x: number,
	_y: number,
	_padLeft: number,
	_padRight: any,
	_padTop: any,
	_padBottom: number?,
	_liquid: any?,
	_alpha: number?
)
	notPorted("rendering")
end

-- Java's LiquidBlock.LiquidBuild.
local LiquidBuild: any = setmetatable({}, Building)
LiquidBuild.__index = LiquidBuild
LiquidBlock.LiquidBuild = LiquidBuild
LiquidBlock.buildClass = LiquidBuild

function LiquidBuild.draw(_self: any)
	notPorted("rendering")
end

-- Whether x is a LiquidBlock: its class, or a superclass of its class, is LiquidBlock.
function LiquidBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidBlock
