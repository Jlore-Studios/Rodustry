--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ctype/MappableContent.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the constructor is construct() (Content's header).

-- Content with a name, by which Vars.content finds it.
local Content = require("./Content")
local Vars = require("../Vars")

local MappableContent = setmetatable({}, Content)
MappableContent.__index = MappableContent

export type MappableContent = any

-- MappableContent(name): the name, as the current mod prefixes it, registered by name.
function MappableContent.construct(self: MappableContent, name: string)
	Content.construct(self)
	self.name = Vars.content:transformName(name)
	Vars.content:handleMappableContent(self)
end

function MappableContent.toString(self: MappableContent): string
	return self.name
end

return MappableContent
