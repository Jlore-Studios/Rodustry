--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Core.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the statics rendering reads; no app, files, assets or executor.

-- Arc's globals: what a launcher fills in, null until then, and the same here. Java's static fields are this module's
-- fields.
--
-- Partial (port/status.json): reading a static that isn't ported yet (app, files, assets, bundle, executor, gl, gl20,
-- gl30) errors "not yet ported".
local Core = {
	-- The window's size and frame times. A host sets an object with upstream Graphics' methods (getWidth, getHeight).
	graphics = nil :: any,
	-- The audio player. Null in a headless game, and here until a host sets one.
	audio = nil :: any,
	input = nil :: any,
	settings = nil :: any,
	camera = nil :: any,
	-- What Draw draws into: src/view/DrawList, or null.
	batch = nil :: any,
	scene = nil :: any,
	atlas = nil :: any,
}

local NOT_PORTED = table.freeze({
	app = "Application",
	files = "Files",
	assets = "AssetManager",
	bundle = "I18NBundle",
	executor = "Threads",
	gl = "GL20",
	gl20 = "GL20",
	gl30 = "GL30",
})

return setmetatable(Core, {
	__index = function(_, key: any): any
		local what = NOT_PORTED[key]
		if what ~= nil then
			error(`Core: not yet ported ({what})`, 2)
		end
		return nil
	end,
})
