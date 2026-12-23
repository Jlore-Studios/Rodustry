--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Publishable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the interface is a type, its default methods functions of the module.

-- Defines a piece of content that can be published on the Workshop. A class that implements it copies the default
-- methods it doesn't define (extraTags, hasSteamID, prePublish). There is no Workshop here, so Vars.steam is never true.
local Seq = require("../arc/struct/Seq")
local Vars = require("../Vars")

export type Publishable = {
	-- The workshop item ID, or nil if this isn't on the workshop.
	getSteamID: (self: any) -> string?,
	-- Adds a steam ID to this item once it's published. Should save the item to make sure this change is persisted.
	addSteamID: (self: any, id: string) -> (),
	-- Removes the item ID; called when the item isn't found.
	removeSteamID: (self: any) -> (),
	-- The default title of the listing.
	steamTitle: (self: any) -> string,
	-- The standard steam listing description, may be nil. This is editable by users after release.
	steamDescription: (self: any) -> string?,
	-- The tag that this content has, e.g. 'schematic' or 'map'.
	steamTag: (self: any) -> string,
	-- A folder (an Fi) with everything needed for this piece of content in it; does not need to be a copy.
	createSteamFolder: (self: any, id: string) -> any,
	-- A preview file PNG (an Fi).
	createSteamPreview: (self: any, id: string) -> any,
}

local Publishable = {}

-- Any extra tags to add to this item.
function Publishable.extraTags(_self: any): Seq.Seq
	return Seq.new(0)
end

-- Whether this item is or was once on the workshop.
function Publishable.hasSteamID(self: any): boolean
	return self:getSteamID() ~= nil and Vars.steam
end

-- Called before this item is published. Returns true to signify that everything is cool and good, or false to signify
-- that the user has done something wrong. If false is returned, make sure to show a dialog explaining the error.
function Publishable.prePublish(_self: any): boolean
	return true
end

return Publishable
