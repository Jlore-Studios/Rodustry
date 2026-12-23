--!strict
-- Rodustry: original file (GPL-3.0).
-- The files a player keeps between visits: the server's shelf of them (roblox/server/Kept), the data store behind it
-- (roblox/server/Store), and the client's end (roblox/client/Kept).

local assert = require("../assert")
local host = require("./host")
local Rand = require("../../src/core/arc/math/Rand")

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out: any = {}
	for key, one in value do
		out[key] = copy(one)
	end
	return out
end

local function bytes(size: number, seed: number): buffer
	local rand = Rand.new(seed)
	local out = buffer.create(size)
	for i = 0, size - 1 do
		buffer.writeu8(out, i, rand:randomInt(0, 255))
	end
	return out
end

local function text(files: any): { [string]: string }
	local out = {}
	for name, one in files do
		out[name] = buffer.tostring(one)
	end
	return out
end

type Roblox = {
	-- What the data store has, by key, and whose each is.
	data: { [string]: any },
	owners: { [string]: { number } },
	writes: number,
	-- Called before each request: it may error or yield.
	before: () -> (),
	-- The seconds that were waited, in order.
	waited: { number },
	now: number,
	server: (job: string) -> Server,
}

type Server = {
	world: any,
	store: any,
	kept: any,
	Kept: any,
	refused: { string },
	-- The machine of a player on this server: roblox/client/Kept.
	client: (player: any) -> any,
	-- The threads that yield.
	threads: { thread },
}

-- Data stores, and servers that share them.
local function setup(): Roblox
	local roblox: any = { data = {}, owners = {}, writes = 0, waited = {}, now = 1000 }
	function roblox.before() end
	function roblox.server(job: string): Server
		local server: any = { world = host.new(), refused = {}, threads = {} }
		server.world.services.DataStoreService = {
			GetDataStore = function(_self: any, name: string): any
				assert.equal(name, "RodustryFiles")
				if roblox.unpublished then
					error("You must publish this place to the web to access DataStore.", 0)
				end
				return {
					UpdateAsync = function(_store: any, key: string, change: (any) -> (any, any)): any
						roblox.before()
						local value, owners = change(copy(roblox.data[key]))
						if value == nil then
							return nil
						end
						roblox.data[key], roblox.owners[key] = copy(value), owners
						roblox.writes += 1
						return copy(value)
					end,
				}
			end,
		}
		local function wait(seconds: number)
			table.insert(roblox.waited, seconds)
			roblox.now += seconds
			if roblox.meanwhile ~= nil then
				roblox.meanwhile()
			end
		end
		server.store = server.world.load("roblox/server/Store").new(job, wait)
		server.Kept = server.world.load("roblox/server/Kept")
		server.kept = server.Kept.new({
			store = server.store,
			clock = function(): number
				return roblox.now
			end,
			wait = wait,
			spawn = function(run: () -> ())
				local thread = coroutine.create(run)
				table.insert(server.threads, thread)
				assert.truthy(coroutine.resume(thread))
			end,
			refused = function(_player: any, name: string?)
				table.insert(server.refused, name or "all")
			end,
		})
		local remotes: { [string]: any } = {}
		for _, class in { "RemoteFunction", "RemoteEvent" } do
			server.world.makers[class] = function(): any
				local remote: any = { OnServerEvent = host.signal() }
				return setmetatable(remote, {
					__newindex = function(_self: any, field: string, value: any)
						rawset(remote, field, value)
						if field == "Name" then
							remotes[value] = remote
						end
					end,
				})
			end
		end
		server.kept:serve()
		for _, remote in remotes do
			assert.truthy(remote.Parent ~= nil)
		end
		function server.client(player: any): any
			local machine = host.new()
			machine.replicated.RodustryKept = {
				InvokeServer = function(_self: any, ...: any): ...any
					return remotes.RodustryKept.OnServerInvoke(player, ...)
				end,
			}
			machine.replicated.RodustryKeep = {
				FireServer = function(_self: any, ...: any)
					remotes.RodustryKeep.OnServerEvent:fire(player, ...)
				end,
			}
			return machine.load("roblox/client/Kept")
		end
		return server
	end
	return roblox
end

local ANA = { UserId = 7, Name = "ana" }

return {
	["a place that was never published plays on, and tells that nothing is kept"] = function()
		local roblox: any = setup()
		roblox.unpublished = true
		local server = roblox.server("one")
		local files, saving = server.client(ANA).get()
		assert.equal(files, {})
		assert.equal(saving, false)
		assert.truthy(string.find(server.world.warnings[1], "You must publish this place", 1, true))
		server.kept:remove(ANA)
		assert.equal(roblox.data, {})
	end,

	["what a player keeps is there on the next visit, on another server"] = function()
		local roblox = setup()
		local first = roblox.server("one")
		local client = first.client(ANA)
		local files, saving = client.get()
		assert.equal(files, {})
		assert.equal(saving, true)
		local large = bytes(200000, 1)
		client.keep({
			{ name = "settings.bin", bytes = bytes(300, 2) },
			{ name = "saves/é 1.msav", bytes = large },
			{ name = "empty", bytes = bytes(0, 3) },
			{ name = "gone", bytes = bytes(5, 4) },
		})
		client.keep({ { name = "gone" }, { name = "never there" }, { name = "settings.bin", bytes = bytes(10, 5) } })
		client.keep({})
		first.kept:remove(ANA)
		assert.equal(first.kept.shelves, {})
		assert.equal(roblox.owners, { player_7 = { 7 } })
		assert.equal(roblox.data.player_7.holder, nil)

		local second = roblox.server("two")
		local back, again = second.client(ANA).get()
		assert.equal(text(back), {
			["settings.bin"] = buffer.tostring(bytes(10, 5)),
			["saves/é 1.msav"] = buffer.tostring(large),
			empty = "",
		})
		assert.equal(again, true)
		assert.equal(#roblox.waited, 0)
		assert.equal(second.world.warnings, {})
		-- They are handed out as often as they are asked for, as they are now.
		second.client(ANA).keep({ { name = "empty" } })
		assert.equal(text((second.client(ANA).get())).empty, nil)
	end,

	["changes are saved now and then, and large files less often"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		client.get()
		local writes = roblox.writes
		server.kept:update()
		client.keep({ { name = "a", bytes = bytes(3, 1) } })
		server.kept:update()
		assert.equal(roblox.writes, writes)
		roblox.now += server.Kept.SECONDS
		server.kept:update()
		assert.equal(roblox.writes, writes + 1)
		assert.equal(roblox.data.player_7.holder, "one")
		-- Nothing new, nothing to save.
		roblox.now += 1000
		server.kept:update()
		assert.equal(roblox.writes, writes + 1)
		client.keep({ { name = "b", bytes = buffer.create(1500000) } })
		server.kept:update()
		assert.equal(roblox.writes, writes + 2)
		client.keep({ { name = "a", bytes = bytes(3, 2) } })
		-- Two million characters, of four million a minute, twice.
		roblox.now += 59
		server.kept:update()
		assert.equal(roblox.writes, writes + 2)
		roblox.now += 2
		server.kept:update()
		assert.equal(roblox.writes, writes + 3)
	end,

	["a save that fails is made up for, and one that is refused is the last"] = function()
		local roblox = setup()
		local first = roblox.server("one")
		local client = first.client(ANA)
		client.get()
		client.keep({ { name = "a", bytes = bytes(3, 1) } })
		roblox.before = function()
			error("503: not now")
		end
		roblox.now += 100
		first.kept:update()
		assert.equal(#first.world.warnings, 1)
		assert.equal(roblox.data.player_7.files, {})
		roblox.before = function() end
		roblox.now += 100
		first.kept:update()
		assert.equal(roblox.data.player_7.files.a ~= nil, true)
		-- Another server takes the files.
		roblox.server("two").client(ANA).get()
		local tries = 0
		roblox.before = function()
			tries += 1
		end
		for i = 1, 3 do
			client.keep({ { name = "a", bytes = bytes(3, 1 + i) } })
			roblox.now += 100
			first.kept:update()
		end
		assert.equal(tries, 1)
		assert.equal(#first.world.warnings, 2)
		assert.equal(first.kept.shelves[ANA].held, false)
		assert.equal(roblox.data.player_7.holder, "two")
	end,

	["whose data it is, and how much room it takes"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		for id, owners in { [-1] = {}, [0] = {}, [1] = { 1 } } do
			server.store:load(id)
			assert.equal(roblox.owners[`player_{id}`], owners)
		end
		local Store = server.world.load("roblox/server/Store")
		assert.equal(Store.sizeOf("ab", buffer.create(4)), 12 + 8 + 6)
		local client = server.client(ANA)
		client.get()
		local shelf = server.kept.shelves[ANA]
		-- What was handed out isn't kept twice.
		assert.equal(shelf.chunks, {})
		assert.equal({ shelf.size, shelf.count }, { 0, 0 })
		client.keep({ { name = "gone" }, { name = "ab", bytes = buffer.create(4) } })
		assert.equal({ shelf.size, shelf.count }, { 26, 1 })
		client.keep({ { name = "ab", bytes = buffer.create(1) } })
		assert.equal({ shelf.size, shelf.count }, { 22, 1 })
		client.keep({ { name = "ab" } })
		assert.equal({ shelf.size, shelf.count }, { 0, 0 })
		-- All the room there is, to the character: 6 for each of the name's, and 4 for each 3 bytes.
		server.Kept.MOST = 6 + 4 * 10 + 6
		client.keep({ { name = "a", bytes = buffer.create(31) } })
		assert.equal(server.refused, { "a" })
		client.keep({ { name = "a", bytes = buffer.create(30) } })
		assert.equal(shelf.size, server.Kept.MOST)
		-- Were there less of it, a file could still change for one no larger.
		server.Kept.MOST = 10
		client.keep({ { name = "a", bytes = buffer.create(29) } })
		assert.equal(buffer.len(shelf.files.a), 29)
		assert.equal(server.refused, { "a" })
	end,

	["a server waits for the one before it to let go, and then takes the files"] = function()
		local roblox = setup()
		local first, second = roblox.server("one"), roblox.server("two")
		local client = first.client(ANA)
		client.get()
		client.keep({ { name = "a", bytes = bytes(3, 1) } })
		-- The first saves while the second waits.
		local rounds = 0
		roblox.meanwhile = function()
			rounds += 1
			if rounds == 2 then
				first.kept:remove(ANA)
			end
		end
		assert.equal(text((second.client(ANA).get())), { a = buffer.tostring(bytes(3, 1)) })
		assert.equal(roblox.waited, { 2, 2 })

		-- One that never lets go: a server that broke down.
		table.clear(roblox.waited)
		roblox.meanwhile = nil
		local third = roblox.server("three")
		local taken, saving = third.client(ANA).get()
		assert.equal(text(taken), { a = buffer.tostring(bytes(3, 1)) })
		assert.equal(saving, true)
		assert.equal(roblox.waited, { 2, 2, 2, 2, 2 })
		-- What it saves from then on isn't taken.
		second.client(ANA).keep({ { name = "a", bytes = bytes(3, 9) } })
		local before = copy(roblox.data)
		second.kept:remove(ANA)
		assert.equal(roblox.data, before)
		assert.equal(#second.world.warnings, 1)
		assert.equal(#roblox.waited, 5)
		third.kept:remove(ANA)
		assert.equal(roblox.data.player_7.holder, nil)
	end,

	["files that can't be loaded aren't written over"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		roblox.data.player_7 = { version = 1, files = { a = "AQID" } }
		roblox.before = function()
			error("503: not now")
		end
		local client = server.client(ANA)
		local files, saving = client.get()
		assert.equal(files, {})
		assert.equal(saving, false)
		assert.equal(#server.world.warnings, 1)
		roblox.before = function() end
		client.keep({ { name = "a", bytes = bytes(3, 1) } })
		roblox.now += 1000
		server.kept:update()
		server.kept:remove(ANA)
		assert.equal(roblox.data, { player_7 = { version = 1, files = { a = "AQID" } } })
		-- On the next visit they are there.
		assert.equal(text((client.get())), { a = "\1\2\3" })
		server.kept:remove(ANA)

		-- Those of a newer place stay as they are, too.
		roblox.data.player_7 = { version = 2, more = 1 }
		assert.equal(select(2, client.get()), false)
		server.kept:remove(ANA)
		assert.equal(roblox.data.player_7, { version = 2, more = 1 })
	end,

	["the last save is tried again, for a while"] = function()
		for failures, saved in { [0] = true, [3] = true, [4] = false } do
			local roblox = setup()
			local server = roblox.server("one")
			local client = server.client(ANA)
			client.get()
			client.keep({ { name = "a", bytes = bytes(3, 1) } })
			local tries = 0
			roblox.before = function()
				tries += 1
				if tries <= failures then
					error("503: not now")
				end
			end
			server.kept:remove(ANA)
			assert.equal(tries, math.min(failures + 1, 4))
			assert.equal(roblox.data.player_7.files.a ~= nil, saved)
			assert.equal(roblox.data.player_7.holder, if saved then nil else "one")
			assert.equal(#server.world.warnings, failures)
			assert.equal(roblox.waited, table.move({ 1, 2, 4 }, 1, math.min(failures, 3), 1, {}))
			assert.equal(server.kept.closing, 0)
		end
	end,

	["a save under way is waited for, and what changes meanwhile isn't lost"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		client.get()
		client.keep({ { name = "a", bytes = bytes(3, 1) } })
		roblox.now += 100
		roblox.before = function()
			coroutine.yield()
		end
		server.kept:update()
		client.keep({ { name = "b", bytes = bytes(3, 2) } })
		-- Not two at once.
		roblox.now += 100
		server.kept:update()
		assert.equal(#server.threads, 1)
		roblox.before = function() end
		roblox.meanwhile = function()
			roblox.meanwhile = nil
			assert.truthy(coroutine.resume(server.threads[1]))
		end
		server.kept:remove(ANA)
		assert.equal(roblox.waited, { 0.1 })
		local files = roblox.data.player_7.files
		assert.truthy(files.a ~= nil and files.b ~= nil)
		assert.equal(roblox.data.player_7.holder, nil)
	end,

	["one who is back before their last save is done gets what it saved"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		client.get()
		client.keep({ { name = "a", bytes = bytes(3, 1) } })
		roblox.before = function()
			coroutine.yield()
		end
		local leaving = coroutine.create(function()
			server.kept:remove(ANA)
		end)
		coroutine.resume(leaving)
		roblox.before = function() end
		local rounds = 0
		roblox.meanwhile = function()
			rounds += 1
			if rounds == 2 then
				assert.truthy(coroutine.resume(leaving))
			end
		end
		-- The same user, who is another Player to Roblox now.
		local again = { UserId = ANA.UserId, Name = "ana" }
		assert.equal(text((server.client(again).get())), { a = buffer.tostring(bytes(3, 1)) })
		assert.equal(rounds, 2)
		assert.equal(roblox.data.player_7.holder, "one")
		server.client(again).keep({ { name = "b", bytes = bytes(3, 2) } })
		server.kept:remove(again)
		local files = roblox.data.player_7.files
		assert.truthy(files.a ~= nil and files.b ~= nil)
		assert.equal(server.world.warnings, {})
	end,

	["one who leaves while their files are loaded lets go of them"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		roblox.before = function()
			coroutine.yield()
		end
		local got: any
		local thread = coroutine.create(function()
			got = { client.get() }
		end)
		coroutine.resume(thread)
		-- Asked twice at once, it says that it can't.
		assert.equal({ server.kept:get(ANA, 1) }, { nil, 0, false } :: any)
		roblox.before = function() end
		roblox.meanwhile = function()
			roblox.meanwhile = nil
			coroutine.resume(thread)
		end
		server.kept:remove(ANA)
		assert.equal(roblox.data.player_7, { version = 1, files = {} })
		assert.equal(server.kept.shelves, {})
		assert.truthy(got ~= nil)
	end,

	["as the server closes, everyone's are saved"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local players = {}
		for i = 1, 3 do
			players[i] = { UserId = -i, Name = `player {i}` }
			local client = server.client(players[i])
			client.get()
			client.keep({ { name = "a", bytes = bytes(3, i) } })
		end
		roblox.before = function()
			coroutine.yield()
		end
		roblox.meanwhile = function()
			for _, thread in server.threads do
				if coroutine.status(thread) == "suspended" then
					coroutine.resume(thread)
					return
				end
			end
		end
		-- One of them leaves by themselves just then.
		server.kept.options.spawn(function()
			server.kept:remove(players[2])
		end)
		server.kept:close()
		assert.equal(roblox.waited, { 0.1, 0.1, 0.1 })
		for i = 1, 3 do
			local saved = roblox.data[`player_-{i}`]
			assert.equal({ saved.holder, saved.files.a ~= nil }, { nil, true } :: any)
			-- Studio's test players are nobody.
			assert.equal(roblox.owners[`player_-{i}`], {})
		end
		assert.equal(roblox.writes, 6)
	end,

	["a player keeps no more than there is room for"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		client.get()
		client.keep({ { name = "large", bytes = buffer.create(2900000) } })
		assert.equal(server.refused, {})
		client.keep({ { name = "more", bytes = buffer.create(200000) }, { name = "small", bytes = buffer.create(10) } })
		assert.equal(server.refused, { "more" })
		local shelf = server.kept.shelves[ANA]
		assert.equal(shelf.count, 2)
		assert.truthy(shelf.size <= server.Kept.MOST)
		-- What the store takes for it is no more than was counted.
		server.kept:remove(ANA)
		local size = 0
		for name, saved in roblox.data.player_7.files do
			size += #name + #saved + 6
		end
		assert.truthy(size <= server.Kept.MOST, tostring(size))

		roblox.now += 1000
		local many = server.client(ANA)
		many.get()
		many.keep({ { name = "large" } })
		local changes = {}
		for i = 1, server.Kept.MOST_FILES + 5 do
			changes[i] = { name = `file {i}`, bytes = buffer.create(1) }
		end
		many.keep(changes)
		assert.equal(server.kept.shelves[ANA].count, server.Kept.MOST_FILES)
		assert.equal(#server.refused, 1 + 6)
		-- One that is there can still change.
		many.keep({ { name = "file 1", bytes = buffer.create(2) } })
		assert.equal(#server.refused, 7)
	end,

	["what a machine makes up does no harm"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		local kept = server.kept
		local KeptFiles = server.world.load("roblox/shared/KeptFiles")
		-- Before the files are loaded.
		client.keep({ { name = "a", bytes = bytes(3, 1) } })
		assert.equal(kept.shelves, {})
		client.get()
		for _, number in { 0, -1, 2, 1.5, 0 / 0, "1", {} } :: { any } do
			assert.equal((kept:get(ANA, number)), nil)
		end
		for _, chunk in { 5, "text", {}, true } :: { any } do
			kept:take(ANA, chunk)
		end
		for _, name in { "", string.rep("n", 201), "\255", 5, {} } :: { any } do
			client.keep({ { name = name, bytes = bytes(3, 1) } })
		end
		client.keep({ { name = "a", bytes = "text" :: any } })
		client.keep({ { name = string.rep("n", 200), bytes = bytes(3, 1) } })
		assert.equal(kept.shelves[ANA].count, 1)
		-- A length that is a lie ends what this machine can say.
		local lie = buffer.create(4)
		buffer.writeu32(lie, 0, 4294967295)
		kept:take(ANA, lie)
		client.keep({ { name = "b", bytes = bytes(3, 1) } })
		assert.equal(kept.shelves[ANA].count, 1)
		assert.equal(kept.shelves[ANA].held, true)
		-- They hear of it, once.
		assert.equal(server.refused, { "all" })

		-- More than a player may send.
		local bo = { UserId = 8, Name = "bo" }
		local other = server.client(bo)
		other.get()
		for _ = 1, 3 do
			other.keep({ { name = "a", bytes = buffer.create(2900000) } })
		end
		assert.equal(kept.shelves[bo].reader.broken, true)
		assert.equal(server.refused, { "all", "all" })
		-- And ask for.
		local answers = 0
		for _ = 1, 500 do
			answers += if select(2, kept:get(bo, 1)) > 0 then 1 else 0
		end
		assert.equal(answers, 199)
		assert.equal(KeptFiles.unpack(KeptFiles.pack({})), {})
	end,

	["a client that hears nothing has no files, and says so"] = function()
		local machine = host.new()
		machine.replicated.RodustryKept = {
			InvokeServer = function()
				error("the server is gone")
			end,
		}
		local files, saving = machine.load("roblox/client/Kept").get()
		assert.equal(files, {})
		assert.equal(saving, false)
	end,
}
