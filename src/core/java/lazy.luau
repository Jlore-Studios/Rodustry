--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A module required on first use, for classes that use each other: lazy(function() return require("./Other") end) is a
-- function that returns it. It keeps the module, since a require runs in full on each call, and that takes longer than
-- most of what the caller does.
return function(load: () -> any): () -> any
	local module: any = nil
	return function(): any
		if module == nil then
			module = load()
		end
		return module
	end
end
