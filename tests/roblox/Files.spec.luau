--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's files on Roblox: upstream's own, from tools/files' pieces to a client that reads them, and the player's
-- (roblox/client/host/HostFiles), which are kept from one visit to the next.

local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local lib = require("../../tools/files/lib")
local roblox: any = require("@lune/roblox")
local Core = require("../../src/core/arc/Core") :: any
local Fi = require("../../src/core/arc/files/Fi") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Settings = require("../../src/core/arc/Settings") :: any

-- The folder that Rojo makes of files, by path.
local function folderOf(files: { [string]: string }): any
	local root = roblox.Instance.new("Folder")
	for path, bytes in files do
		local at = root
		for _, name in string.split(path, "/") do
			local child = at:FindFirstChild(name)
			if child == nil then
				child = roblox.Instance.new("Folder")
				child.Name = name
				child.Parent = at
			end
			at = child
		end
		for name, piece in lib.pieces(bytes) do
			assert.truthy(#piece <= lib.MOST and utf8.len(piece) ~= nil, name)
			local value = roblox.Instance.new("StringValue")
			value.Name, value.Value = name, piece
			value.Parent = at
		end
	end
	return root
end

local function text(bytes: buffer?): string?
	return if bytes ~= nil then buffer.tostring(bytes) else nil
end

local function names(changes: { any }): string
	local out = {}
	for _, change in changes do
		table.insert(out, `{change.name}={text(change.bytes)}`)
	end
	return table.concat(out, " ")
end

return keep({ Core, FileSystem }, {
	["a file comes back from its pieces as it was"] = function()
		local long = string.rep("a", lib.MOST - 1) .. string.rep("é中😀", 50000)
		local bytes = {}
		for i = 0, 255 do
			table.insert(bytes, string.char(i))
		end
		local files = {
			["bundles/bundle.properties"] = long,
			["maps/a/b.msav"] = string.rep(table.concat(bytes), 700),
			locales = "en\nde",
			crlf = "a\r\nb",
			nothing = "",
		}
		local folder = folderOf(files)
		assert.truthy(folder.bundles["bundle.properties"]:FindFirstChild("t3") ~= nil)
		local GameFiles = host.new().load("roblox/shared/GameFiles")
		for path, want in files do
			assert.truthy(text(GameFiles.read(folder, path)) == want, path)
		end
		for _, path in { "maps", "maps/a", "nope", "locales/t1", "", "maps/a/b.msav/b1" } do
			assert.equal(GameFiles.read(folder, path), nil)
		end
		assert.equal(GameFiles.read(nil, "locales"), nil)
	end,

	["the server hands a client the texts, and no more than it may ask for"] = function()
		local world = host.new()
		local leaving = host.signal()
		local storage = roblox.Instance.new("Folder")
		local folder = folderOf({ ["bundles/bundle_de.properties"] = "a = b", ["maps/a.msav"] = "x", locales = "de" })
		folder.Name = "RodustryFiles"
		folder.Parent = storage
		world.services.ServerStorage = storage
		world.services.Players = { PlayerRemoving = leaving }
		local remote: any = {}
		world.makers.RemoteFunction = function()
			return remote
		end
		local now = 0
		local Files = world.load("roblox/server/Files")
		Files.serve(function()
			return now
		end)
		assert.equal(remote.Name, "RodustryFiles")
		-- The server's own game reads them too.
		assert.equal(text(world.load("src/core/java/FileSystem").current.resource("maps/a.msav")), "x")
		assert.equal(remote.Parent, world.services.ReplicatedStorage)
		local ana, bo = {}, {}
		assert.equal(text(remote.OnServerInvoke(ana, "bundles/bundle_de.properties")), "a = b")
		assert.equal(text(Files.read("maps/a.msav")), "x")
		for _, bad in { "maps/a.msav", "bundles/../locales", "bundles", 5, {} } :: { any } do
			assert.equal(remote.OnServerInvoke(ana, bad), nil)
		end
		assert.equal(remote.OnServerInvoke(ana, nil), nil)
		assert.equal(remote.OnServerInvoke(ana, "bundles/bundle_xx.properties"), nil)
		for _ = 3, Files.ASKS do
			assert.equal(text(remote.OnServerInvoke(ana, "locales")), "de")
		end
		assert.equal(remote.OnServerInvoke(ana, "locales"), nil)
		assert.equal(text(remote.OnServerInvoke(bo, "locales")), "de")
		now = 1
		assert.equal(text(remote.OnServerInvoke(ana, "locales")), "de")
		assert.equal(remote.OnServerInvoke(ana, "locales"), nil)
		leaving:fire(ana)
		assert.equal(text(remote.OnServerInvoke(ana, "locales")), "de")
	end,

	["a client asks for a file once"] = function()
		local world = host.new()
		local asked, down = {}, true
		world.replicated.RodustryFiles = {
			InvokeServer = function(_self: any, path: string): buffer?
				table.insert(asked, path)
				if down then
					error("no answer")
				end
				return if path == "locales" then buffer.fromstring("en") else nil
			end,
		}
		local files = world.load("roblox/client/Files").new()
		local resource = files.resource
		assert.equal(resource("locales"), nil)
		assert.equal(#world.warnings, 1)
		down = false
		for _ = 1, 3 do
			assert.equal(text(resource("locales")), "en")
			assert.equal(resource("contributors"), nil)
			assert.equal(resource("cursors/hand.png"), nil)
		end
		assert.equal(asked, { "locales", "locales", "contributors" })
		-- Once the game runs, nothing waits for the server.
		files.close()
		assert.equal(
			{ asked[4], asked[5], asked[6] },
			{ "logicids.dat", "sprites/block_colors.png", "sprites/error.png" }
		)
		assert.equal(resource("bundles/bundle.properties"), nil)
		assert.equal(text(resource("locales")), "en")
		assert.equal(#asked, 6)
	end,

	["what the player saves is handed out to be kept"] = function()
		local HostFiles = host.new().load("roblox/client/host/HostFiles")
		local files = HostFiles.new({ ["saves/1.msav"] = buffer.fromstring("one"), a = buffer.fromstring("A") })
		files:use()
		local data = Fi.new(HostFiles.DIRECTORY)
		assert.equal(data:child("saves/1.msav"):readString(), "one")
		assert.equal(#files:changes(), 0)

		data:child("maps/x/y.msav"):writeString("map")
		data:child("settings.bin"):writeString("s")
		data:child("settings_backups"):child("1.bin"):writeString("s")
		data:child("settings_backup.bin"):writeString("s")
		data:child("tmp/1"):writeString("s")
		Fi.new("/tmp/2"):writeString("s")
		Fi.new("/database"):writeString("s")
		assert.equal(names(files:changes()), "maps/x/y.msav=map settings.bin=s")
		assert.equal(#files:changes(), 0)

		-- The same again is no change, and neither is what came and went.
		data:child("settings.bin"):writeString("s")
		data:child("b"):writeString("b")
		data:child("b"):delete()
		data:child("a"):writeString("B")
		data:child("a"):writeString("A")
		assert.equal(#files:changes(), 0)
		data:child("saves/1.msav"):delete()
		data:child("settings.bin"):writeString("t", true)
		assert.equal(names(files:changes()), "saves/1.msav=nil settings.bin=st")

		-- A directory's files move with it, out of what is kept too.
		data:child("maps"):moveTo(data:child("worlds"))
		assert.equal(names(files:changes()), "maps/x/y.msav=nil worlds/x/y.msav=map")
		assert.equal(FileSystem.current.stat("/data/worlds/x/y.msav"), "file")
		FileSystem.current.rename("/data/worlds", "/data/maps")
		assert.equal(names(files:changes()), "maps/x/y.msav=map worlds/x/y.msav=nil")
		FileSystem.current.rename("/data/maps", "/data/tmp/maps")
		assert.equal(names(files:changes()), "maps/x/y.msav=nil")
	end,

	["the next visit has the settings of the last"] = function()
		local HostFiles = host.new().load("roblox/client/host/HostFiles")
		local function visit(kept: { [string]: buffer }): (any, any)
			local files = HostFiles.new(kept)
			files:use()
			local settings = Settings.new()
			settings:setDataDirectory(Fi.new(HostFiles.DIRECTORY))
			settings:load()
			return files, settings
		end
		local files, settings = visit({})
		settings:put("name", "Ana")
		settings:putInt("uiscale", 125)
		settings:manualSave()
		local kept = {}
		for _, change in files:changes() do
			kept[change.name] = change.bytes
		end
		local _, later = visit(kept)
		assert.equal({ later:getString("name"), later:getInt("uiscale") }, { "Ana", 125 } :: { any })
	end,
})
