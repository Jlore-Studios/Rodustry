--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/Loadable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's default methods, to inherit or copy.

-- Something that loads itself, given to AssetManager.load. A class whose metatable is this one inherits its defaults;
-- one that extends another class copies the methods it doesn't define (CLAUDE.md, rule 3).
local AssetDescriptor = require("./AssetDescriptor")

local Loadable = {}
Loadable.__index = Loadable

function Loadable.loadAsync(_self: any) end

function Loadable.loadSync(_self: any) end

-- The simple name of its class.
function Loadable.getName(self: any): string
	return AssetDescriptor.classOf(getmetatable(self)):getSimpleName()
end

-- A Seq of AssetDescriptors, or nil.
function Loadable.getDependencies(_self: any): any
	return nil
end

return table.freeze(Loadable)
