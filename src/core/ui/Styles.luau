--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Styles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the names the stats' displays use; load is the ui lane's.

-- The styles of the interface's elements. As in Java, each is nil until load gives it.
--
-- Not yet ported: load, and every style the stats don't use.
local Styles = {}

Styles.grayPanel = nil :: any -- a Drawable
Styles.emptyi = nil :: any -- an ImageButtonStyle
Styles.outlineLabel = nil :: any -- a LabelStyle

function Styles.load()
	error("Styles: not yet ported (load)", 2)
end

return Styles
