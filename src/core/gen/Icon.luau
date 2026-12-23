--!strict
-- Rodustry: original file (GPL-3.0).

-- The interface's icons, which upstream generates as mindustry.gen.Icon: a TextureRegionDrawable by each name. As in Java,
-- each is nil until load gives it.
--
-- Not yet ported: load, and every icon the stats don't use.
local Icon = {}

Icon.arrowNoteSmall = nil :: any
Icon.downOpen = nil :: any
Icon.info = nil :: any
Icon.upOpen = nil :: any

function Icon.load()
	error("Icon: not yet ported (load)", 2)
end

return Icon
