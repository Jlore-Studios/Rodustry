--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/Prop.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing; the break sound is nil.

-- A prop: a boulder, a bush, anything units break as they pass.
--
-- Partial (port/status.json): drawBase and icons (rendering) error "not yet ported". The break sound,
-- Sounds.rockBreak, is nil: sounds aren't ported.
local Block = require("../../Block")
local Fx = require("../../../content/Fx")
local Layer = require("../../../graphics/Layer")

local Prop = setmetatable({}, Block)
Prop.__index = Prop

export type Prop = any

function Prop.construct(self: Prop, name: string)
	Block.construct(self, name)
	self.layer = Layer.blockProp

	self.breakable = true
	self.alwaysReplace = true
	self.instantDeconstruct = true
	self.unitMoveBreakable = true
	self.breakEffect = Fx.breakProp
	self.breakSound = nil -- Sounds.rockBreak
end

function Prop.new(name: string): Prop
	local self = setmetatable({}, Prop)
	Prop.construct(self, name)
	return self
end

function Prop.drawBase(_self: Prop, _tile: any)
	error("Prop: not yet ported (rendering)", 2)
end

function Prop.icons(_self: Prop): { any }
	error("Prop: not yet ported (rendering)", 2)
end

return Prop
