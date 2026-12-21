--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/ItemSelection.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: partial: buildTable errors until the scene tables land.

-- The picker a configurable block shows for choosing one content entry (a sorter's item, a
-- factory's unit): a grid of icon buttons over the entries the player has unlocked on this
-- planet, filtered by a search field once the grid runs long, in a scroll pane whose position the
-- block remembers. Picking one hands it (or nothing, on unpicking) to the block's configure.
--
-- The translation: upstream's eight buildTable overloads (with or without the block whose scroll
-- position is kept, the close-on-select flag, and the row and column counts, whose defaults are
-- 5 and 4) are one function here, since every form builds the same scene widgets and the pure
-- core has no scene: buildTable errors "not yet ported" until the UI lands (the Roblox layer's
-- widgets, M16), the same error every block's configuration table gives. The private statics
-- (the search field and the row count) are part of that table building and come with it.
local ItemSelection = {}

local function notPorted(what: string): never
	error(`ItemSelection: not yet ported ({what})`, 3)
end

-- All eight of upstream's buildTable forms, in each one's argument order: an optional leading
-- block, the table to fill, the entries, what reads the current pick, what takes a new one, and
-- then the close-on-select flag and/or the row and column counts.
function ItemSelection.buildTable(...: any)
	local _form = { ... }
	notPorted("scene tables")
end

return ItemSelection
