--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of a campaign with a server as its host (src/api/Campaign.luau): closing(body) runs a test with the game's
-- files at hand, the base parts of tests/baseparts.luau and upstream's own maps, and closes its worlds after it.
-- create(options) makes a world that is a campaign. events(world, ...) are those of the types named, without their ticks.
local fs = require("@lune/fs")
local Api = require("../src/api")
local FileSystem = require("../src/core/java/FileSystem")
local baseparts = require("./baseparts")

local hostcampaign = {}

local open: { any } = {}

-- The game's files, as useFiles takes them.
function hostcampaign.read(path: string): buffer?
	local source = `upstream/mindustry/core/assets/{path}`
	if string.sub(path, 1, 5) == "maps/" and fs.isFile(source) then
		return buffer.fromstring(fs.readFile(source))
	end
	return baseparts.read(path)
end

function hostcampaign.create(options: any?): any
	local all = table.clone(options or {})
	all.campaign = all.campaign or {}
	all.planets = all.planets or { "serpulo" }
	all.seed = all.seed or 3
	local world = Api.createWorld(all)
	table.insert(open, world)
	return world
end

function hostcampaign.closing(body: () -> ()): () -> ()
	return function()
		local before = FileSystem.current.resource
		Api.useFiles(hostcampaign.read)
		local ok, err = pcall(body)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		Api.useFiles(before)
		if not ok then
			error(err, 0)
		end
	end
end

function hostcampaign.events(world: any, ...: string): { any }
	local types, out = { ... }, {}
	for _, event in world:events() do
		if #types == 0 or table.find(types, event.type) ~= nil then
			local plain = table.clone(event)
			plain.tick = nil
			table.insert(out, plain)
		end
	end
	return out
end

return hostcampaign
