--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/Prop.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing; the break sound is nil.

-- A prop: a boulder, a bush, anything units break as they pass.
--
-- Partial (port/status.json): drawBase and icons (rendering) error "not yet ported". The break sound,
-- Sounds.rockBreak, is nil: sounds aren't ported.
local Block = require("../../Block")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")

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

function Prop.drawBase(self: Prop, tile: any)
	Draw.z(self.layer)
	Draw.rect(
		if self.variants > 0
			then self.variantRegions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #self.variantRegions - 1)) + 1]
			else self.region,
		tile:worldx(),
		tile:worldy()
	)
end

function Prop.icons(self: Prop): { any }
	return if self.variants == 0 then Block.icons(self) else { Core.atlas:find(self.name .. "1") }
end

return Prop
