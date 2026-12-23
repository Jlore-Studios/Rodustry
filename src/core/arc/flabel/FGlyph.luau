--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/FGlyph.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Extension of Glyph with additional data exposed to the user.
local Font = require("../graphics/g2d/Font")

local Glyph: any = (Font :: any).Glyph

local FGlyph: any = setmetatable({}, Glyph)
FGlyph.__index = FGlyph

export type FGlyph = any

function FGlyph.new(): FGlyph
	local self: any = Glyph.new()
	setmetatable(self, FGlyph)
	-- GlyphRun this glyph belongs to.
	self.run = nil
	-- Internal index associated with this glyph. Internal use only. Defaults to -1.
	self.internalIndex = -1
	-- Color of this glyph. If set to nil, the run's color will be used. Defaults to nil.
	self.color = nil
	return self
end

function FGlyph.set(self: FGlyph, from: any)
	self.id = from.id
	self.srcX = from.srcX
	self.srcY = from.srcY
	self.width = from.width
	self.height = from.height
	self.u = from.u
	self.v = from.v
	self.u2 = from.u2
	self.v2 = from.v2
	self.xoffset = from.xoffset
	self.yoffset = from.yoffset
	self.xadvance = from.xadvance
	self.kerning = from.kerning -- Keep the same instance, there's no reason to deep clone it
	self.fixedWidth = from.fixedWidth

	self.run = nil
	self.internalIndex = -1
	self.color = nil
end

function FGlyph.reset(self: FGlyph)
	self.id = 0
	self.srcX = 0
	self.srcY = 0
	self.width = 0
	self.height = 0
	self.u = 0
	self.v = 0
	self.u2 = 0
	self.v2 = 0
	self.xoffset = 0
	self.yoffset = 0
	self.xadvance = 0
	self.kerning = nil
	self.fixedWidth = false

	self.run = nil
	self.internalIndex = -1
	self.color = nil
end

return table.freeze(FGlyph) :: any
