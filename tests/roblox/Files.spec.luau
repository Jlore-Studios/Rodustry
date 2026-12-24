--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's files on Roblox: upstream's own, from tools/files' pieces to a client that reads them, and the player's
-- (roblox/client/host/HostFiles), which are kept from one visit to the next.

local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local lib = require("../../tools/files/lib")
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local TextureLoader = require("../../src/core/arc/assets/loaders/TextureLoader") :: any
local upload = require("../../tools/upload/lib")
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
		for _, bad in { "bundles/../locales", "bundles", 5, {} } :: { any } do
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

	["the server lists what a client may ask for, and hands out whole folders"] = function()
		local world = host.new()
		local storage = roblox.Instance.new("Folder")
		local folder = folderOf({
			["baseparts/a b-c.msch"] = "part",
			["maps/default/maze.msav"] = "maze",
			["maps/serpulo/frozenForest.msav"] = "forest",
			["maps/default/notes.txt"] = "no map",
			["previews/maze_v2.png"] = "picture",
			locales = "en",
			secret = "x",
		})
		folder.Name = "RodustryFiles"
		folder.Parent = storage
		world.services.ServerStorage = storage
		world.services.Players = { PlayerRemoving = host.signal() }
		local remote: any = {}
		world.makers.RemoteFunction = function()
			return remote
		end
		world.load("roblox/server/Files").serve(function()
			return 0
		end)
		local ana = {}
		for _ = 1, 2 do
			assert.equal(
				text(remote.OnServerInvoke(ana, "*")),
				"baseparts/a b-c.msch\nlocales\nmaps/default/maze.msav\nmaps/serpulo/frozenForest.msav\npreviews/maze_v2.png"
			)
		end
		local function all(path: string): { [string]: string? }
			local out = {}
			for name, bytes in remote.OnServerInvoke(ana, path) do
				out[name] = text(bytes)
			end
			return out
		end
		assert.equal(all("maps/default/"), { ["maps/default/maze.msav"] = "maze" })
		assert.equal(all("baseparts/"), { ["baseparts/a b-c.msch"] = "part" })
		assert.equal(all("previews/"), { ["previews/maze_v2.png"] = "picture" })
		assert.equal(text(remote.OnServerInvoke(ana, "maps/serpulo/frozenForest.msav")), "forest")
		for _, bad in { "maps/", "maps/serpulo/", "bundles/", "secret", "maps/default/notes.txt" } do
			assert.equal(remote.OnServerInvoke(ana, bad), nil)
		end
	end,

	["a client asks for a file once"] = function()
		local world = host.new()
		local asked, down = {}, true
		local maze = buffer.fromstring("maze")
		world.replicated.RodustryFiles = {
			InvokeServer = function(_self: any, path: string): any
				table.insert(asked, path)
				if down then
					error("no answer")
				elseif path == "*" then
					return buffer.fromstring("locales\nmaps/default/maze.msav")
				elseif path == "maps/default/" then
					return { ["maps/default/maze.msav"] = maze }
				end
				return if path == "locales" then buffer.fromstring("en") else nil
			end,
		}
		local files = world.load("roblox/client/Files").new()
		local resource = files.resource
		assert.equal(resource("locales"), nil)
		assert.equal(files.has("locales"), false)
		assert.equal(files.folder("previews/"), {})
		assert.equal(#world.warnings, 3)
		down = false
		for _ = 1, 3 do
			assert.equal(text(resource("locales")), "en")
			assert.equal(resource("contributors"), nil)
			assert.equal(resource("cursors/hand.png"), nil)
		end
		assert.equal(asked, { "locales", "*", "previews/", "locales", "contributors" })

		-- Whether a file is there is known without it, and a folder's files come together.
		table.clear(asked)
		assert.equal(files.has("maps/default/maze.msav"), true)
		assert.equal(files.has("maps/default/fork.msav"), false)
		assert.equal(files.has("cursors/hand.png"), false)
		assert.equal(asked, { "*" })
		assert.equal(text(resource("maps/default/maze.msav")), "maze")
		assert.equal(resource("maps/default/fork.msav"), nil)
		assert.equal(asked, { "*", "maps/default/" })
	end,

	["what every start reads comes in one answer"] = function()
		local GameFiles = host.new().load("roblox/shared/GameFiles")
		assert.equal(
			table.concat(GameFiles.atStart("pt_BR"), " "),
			"* locales bundles/bundle.properties bundles/global.properties sprites/block_colors.png sprites/error.png "
				.. "bundles/bundle_pt.properties bundles/bundle_pt_BR.properties"
		)
		assert.equal(#GameFiles.atStart("fr"), 7)
		for _, path in GameFiles.atStart("es_419") do
			assert.equal(path == "*" or GameFiles.forClients(path), true, path)
		end

		-- The server's part: of these files, what there is.
		local world = host.new()
		local storage = roblox.Instance.new("Folder")
		local folder = folderOf({
			locales = "en",
			["bundles/bundle.properties"] = "a = b",
			["bundles/bundle_pt.properties"] = "a = c",
			["bundles/bundle_de.properties"] = "a = d",
			["maps/default/maze.msav"] = "maze",
		})
		folder.Name = "RodustryFiles"
		folder.Parent = storage
		world.services.ServerStorage = storage
		world.services.Players = { PlayerRemoving = host.signal() }
		local served: any = {}
		world.makers.RemoteFunction = function()
			return served
		end
		local Server = world.load("roblox/server/Files")
		Server.serve(function()
			return 0
		end)
		local ana = {}
		local start = served.OnServerInvoke(ana, "start/pt_BR")
		local got = {}
		for path, bytes in start do
			got[path] = text(bytes)
		end
		assert.equal(got, {
			["*"] = "bundles/bundle.properties\nbundles/bundle_de.properties\nbundles/bundle_pt.properties\nlocales\nmaps/default/maze.msav",
			locales = "en",
			["bundles/bundle.properties"] = "a = b",
			["bundles/bundle_pt.properties"] = "a = c",
		})
		for _, bad in { "start/", "start/../x", "start/a/b", "start/a_b_c", "start" } do
			assert.equal(served.OnServerInvoke(ana, bad), nil, bad)
		end
		-- It counts as one of the asks that a player has.
		for _ = 1, Server.ASKS do
			served.OnServerInvoke(ana, "start/pt_BR")
		end
		assert.equal(served.OnServerInvoke(ana, "start/pt_BR"), nil)

		-- The client's: what waits for it, waits for that one answer.
		local waiting: { thread }, held = {}, nil :: thread?
		local asked: { string } = {}
		world = host.new()
		world.task.wait = function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end
		world.replicated.RodustryFiles = {
			InvokeServer = function(_self: any, path: string): any
				table.insert(asked, path)
				held = coroutine.running()
				return coroutine.yield()
			end,
		}
		local files = world.load("roblox/client/Files").new()
		-- What has waited may rest too (Breaks), for another frame.
		local function frame()
			for _ = 1, 2 do
				local now = waiting
				waiting = {}
				for _, thread in now do
					assert.equal(coroutine.resume(thread), true)
				end
			end
		end
		local function answer(with: any)
			local thread = held :: thread
			held = nil
			assert.equal(coroutine.resume(thread, with), true)
		end
		local read: { [string]: any } = {}
		local function reads(path: string)
			assert.equal(
				coroutine.resume(coroutine.create(function()
					read[path] = files.resource(path) or "none"
				end)),
				true
			)
		end
		files.start("pt_BR")
		reads("locales")
		reads("bundles/bundle_pt_BR.properties")
		frame()
		assert.equal({ asked, read } :: { any }, { { "start/pt_BR" }, {} } :: { any })
		answer(start)
		frame()
		assert.equal(text(read.locales), "en")
		-- One that isn't there isn't asked for, now or later, nor the list.
		assert.equal(read["bundles/bundle_pt_BR.properties"], "none")
		assert.equal(files.resource("bundles/bundle_xx.properties"), nil)
		assert.equal({ files.has("locales"), files.has("contributors") }, { true, false })
		assert.equal(asked, { "start/pt_BR" })

		-- Two that want a folder at the same time have one answer, and here() says when it has come.
		assert.equal({ files.here("maps/default/"), files.here("locales") }, { false, true })
		reads("maps/default/maze.msav")
		reads("maps/default/maze.msav")
		assert.equal(asked, { "start/pt_BR", "maps/default/" })
		answer({ ["maps/default/maze.msav"] = buffer.fromstring("maze") })
		frame()
		assert.equal(text(read["maps/default/maze.msav"]), "maze")
		assert.equal(files.here("maps/default/"), true)
		assert.equal(asked, { "start/pt_BR", "maps/default/" })
		assert.equal(#world.warnings, 0)

		-- One that the server refuses, for a player who asked too often, isn't an empty folder.
		local fetched: boolean? = nil
		local function fetch()
			assert.equal(
				coroutine.resume(coroutine.create(function()
					fetched = files.fetch("previews/")
				end)),
				true
			)
		end
		fetch()
		answer(nil)
		assert.equal({ fetched, files.here("previews/"), #world.warnings } :: { any }, { false, false, 1 } :: { any })
		fetch()
		answer({})
		assert.equal({ fetched, files.here("previews/") }, { true, true })

		-- Without the start's answer, each file is asked for as it is read.
		files = world.load("roblox/client/Files").new()
		table.clear(asked)
		files.start("en")
		answer(nil)
		assert.equal(#world.warnings, 2)
		reads("locales")
		assert.equal(asked, { "start/en", "locales" })
		answer(buffer.fromstring("de"))
		frame()
		assert.equal(text(read.locales), "de")
	end,

	["the game's files are there before they have come"] = function()
		local world = host.new()
		local read = {}
		local function has(path: string): boolean
			return path == "maps/a.msav"
		end
		local pack = world.load("roblox/client/audio/SoundPack").new({})
		local HostFiles = world.load("roblox/client/host/HostFiles")
		local own = HostFiles.new(
			nil,
			pack:files(function(path: string): buffer?
				table.insert(read, path)
				return if path == "maps/a.msav" then buffer.fromstring("a") else nil
			end, has)
		)
		own:use()
		assert.equal(Core.files:internal("maps/a.msav"):exists(), true)
		assert.equal(Core.files:internal("maps/b.msav"):exists(), false)
		assert.equal(Core.files:internal("sounds/ui/uiButton.ogg"):exists(), true)
		assert.equal(#read, 0)
		assert.equal(Core.files:internal("maps/a.msav"):readString(), "a")
		-- Without `has`, the file itself says.
		local _, there = pack:files(function(path: string): buffer?
			return if path == "x" then buffer.create(0) else nil
		end)
		assert.equal({ there("x"), there("y") }, { true, false })

		-- What a host puts there for the game isn't the player's to keep.
		own:put("previews/a_v2.png", buffer.fromstring("p"))
		assert.equal(Fi.new(HostFiles.DIRECTORY):child("previews/a_v2.png"):readString(), "p")
		assert.equal(#own:changes(), 0)
	end,

	["the lists that upstream's build makes"] = function()
		local function files(folder: string): { string }
			return if folder == "baseparts"
				then { "b.msch", "notes.txt", "a 2.msch", "B.msch" }
				else { "bundle_pt_BR.properties", "bundle.properties", "global.properties", "bundle_be.properties" }
		end
		assert.equal(lib.LISTS.basepartnames(files), "B.msch\na 2.msch\nb.msch")
		assert.equal(lib.LISTS.locales(files), "en\nbe\npt_BR\n")
	end,

	["a picture has the name that tools/upload gives its image"] = function()
		local world = host.new()
		local Pictures = world.load("roblox/client/Pictures")
		world.load("roblox/client/host/HostFiles").new():use()
		local loader = world.load("roblox/client/Textures").new(function(name: string): any
			return Core.files:internal(name)
		end)
		local count = 0
		for path, size in Pictures do
			local texture = loader:loadSync(nil, path, Core.files:internal(path), nil)
			assert.equal(texture.name, upload.nameOf(path))
			assert.equal({ texture.width, texture.height }, size)
			count += 1
		end
		assert.truthy(count > 10)
	end,

	["a map's background is one of the pictures, which a client has by name"] = function()
		local world = host.new()
		local asked: { string } = {}
		world.replicated.RodustryFiles = {
			InvokeServer = function(_self: any, path: string): any
				table.insert(asked, path)
				return if path == "" then buffer.fromstring("locales") else nil
			end,
		}
		local files = world.load("roblox/client/Files").new()
		world.load("roblox/client/host/HostFiles").new(nil, files.resource, files.has):use()
		-- As Renderer.drawBackground asks for it.
		local file = Core.files:internal("sprites/space.png")
		assert.equal({ file:exists(), file:extEquals("png") }, { true, true })
		assert.equal(Core.files:internal("sprites/nothing.png"):exists(), false)
		local loader = world.load("roblox/client/Textures").new(function(name: string): any
			return Core.files:internal(name)
		end)
		local parameter = TextureLoader.TextureParameter.new()
		parameter.wrapU, parameter.wrapV = Texture.TextureWrap.mirroredRepeat, Texture.TextureWrap.mirroredRepeat
		loader:loadAsync(nil, "sprites/space.png", file, parameter)
		local texture = loader:loadSync(nil, "sprites/space.png", file, parameter)
		assert.equal({ texture.name, texture.width }, { "space.png", 2048 } :: { any })
		assert.equal(texture:getUWrap(), Texture.TextureWrap.mirroredRepeat)
		assert.equal(#asked, 0, "the server is asked for what it won't send")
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
		-- What is gone comes first, whatever its name: it makes room for the rest.
		assert.equal(names(files:changes()), "worlds/x/y.msav=nil maps/x/y.msav=map")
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
