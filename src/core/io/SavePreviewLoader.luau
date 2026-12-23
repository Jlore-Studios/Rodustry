--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SavePreviewLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Loads a save's picture, from the file whose name is without the extension it is asked for by. One that doesn't load is
-- deleted.
local Core = require("../arc/Core")
local Log = require("../arc/util/Log")
local TextureLoader = require("../arc/assets/loaders/TextureLoader")
local Throwable = require("../java/Throwable")

local SavePreviewLoader: any = setmetatable({}, TextureLoader)
SavePreviewLoader.__index = SavePreviewLoader

function SavePreviewLoader.new(): any
	local self = TextureLoader.new(function(path: string): any
		return Core.files:absolute(path)
	end)
	return setmetatable(self, SavePreviewLoader)
end

function SavePreviewLoader.loadAsync(self: any, manager: any, fileName: string, file: any, parameter: any?)
	local ok, err =
		pcall(TextureLoader.loadAsync, self, manager, fileName, file:sibling(file:nameWithoutExtension()), parameter)
	if not ok then
		Log.errThrowable(Throwable.of(err))
		file:sibling(file:nameWithoutExtension()):delete()
	end
end

return SavePreviewLoader
