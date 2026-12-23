--!strict
-- Rodustry: original file (GPL-3.0).
-- The pictures of upstream's own maps, which the game makes on its first start and keeps (Maps.loadPreviews). A map takes
-- a client a second to read, and there are 18, so a place comes with them. They are made by the game itself, and have the
-- names it gives them.
local fs = require("@lune/fs")

local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Vars = require("../../src/core/Vars") :: any

-- source: upstream's assets. By name, a map's picture and what else reading it told.
local function previews(source: string): { [string]: string }
	local system = FileSystem.memory()
	system.resource = function(path: string): buffer?
		local file = `{source}/{path}`
		return if fs.isFile(file) then buffer.fromstring(fs.readFile(file)) else nil
	end
	FileSystem.current = system
	Core.files = (require("../../src/core/arc/mock/MockFiles") :: any).new()
	Core.app = {
		post = function(_self: any, run: () -> ())
			run()
		end,
	}
	Core.executor = {
		submit = function(_self: any, run: () -> any)
			run()
		end,
	}
	-- Where a picture that can't be made is looked for: there is none to put in its place.
	local failed = false
	Core.assets = {
		get = function(): any
			failed = true
			return nil
		end,
		getLoader = function(): any
			return nil
		end,
		getAll = function(_self: any, _type: any, out: any): any
			return out
		end,
	}
	Vars.init()
	Vars.initWorld()
	Vars.content:createBaseContent()
	Vars.content:loadColors()
	-- What a block of a map has saved depends on what it consumes.
	Vars.content:init()
	Vars.maps:load()
	Vars.maps:loadPreviews()
	Vars.maps:createAllPreviews()
	if failed then
		error("files: a map's picture can't be made (the log says why)", 0)
	end
	local out: { [string]: string } = {}
	for _, map in Vars.maps.maps do
		for _, file in { map:previewFile(), map:cacheFile() } do
			out[file:name()] = buffer.tostring(file:readBytes())
		end
	end
	return out
end

return previews
