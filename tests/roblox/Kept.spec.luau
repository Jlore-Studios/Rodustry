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
	-- more: options of Kept besides the usual ones.
	server: (job: string, more: any?) -> Server,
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
	function roblox.server(job: string, more: any?): Server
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
		local options: any = {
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
			refused = function(_player: any, name: string?, most: number?)
				table.insert(server.refused, (name or "all") .. (if most ~= nil then ` of {most}` else ""))
			end,
		}
		for name, value in more or {} do
			options[name] = value
		end
		server.kept = server.Kept.new(options)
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

-- A server whose place says how many schematics a player may keep, with a place's side of it: what Ana may, how often
-- it was asked, and what it and her machine heard.
type Limited = {
	may: any,
	asked: number,
	told: { any },
	full: { string },
	server: Server,
	client: any,
	-- Ana's schematics on the server, by name, "a b".
	has: () -> string,
}

local function limited(roblox: Roblox, may: any, answer: ((it: Limited) -> any)?): Limited
	local it: any = { may = may, asked = 0, told = {}, full = {} }
	it.server = roblox.server("limited", {
		mostSchematics = function(player: any): any
			assert.equal(player, ANA)
			it.asked += 1
			if answer ~= nil then
				return answer(it)
			end
			return it.may
		end,
		may = function(_player: any, most: any)
			table.insert(it.told, if most == nil then "none" else most)
		end,
		full = function(_player: any, count: number, most: number)
			table.insert(it.full, `{count} of {most}`)
		end,
	})
	it.client = it.server.client(ANA)
	function it.has(): string
		local names = {}
		for name in it.server.kept.shelves[ANA].files do
			local short = string.match(name, "^schematics/(.+)%.msch$")
			if short ~= nil then
				table.insert(names, short)
			end
		end
		table.sort(names)
		assert.equal(it.server.kept.shelves[ANA].schematics, #names)
		return table.concat(names, " ")
	end
	return it
end

-- A schematic's file, written, whose bytes are those of its text: its name, if it has none.
local function drawn(name: string, what: string?): any
	return { name = `schematics/{name}.msch`, bytes = buffer.fromstring(what or name) }
end

local function erased(name: string): any
	return { name = `schematics/{name}.msch` }
end

-- Ana's files as a visit before left them.
local function visited(roblox: Roblox, names: { string })
	local server = roblox.server("before")
	local client = server.client(ANA)
	client.get()
	for _, name in names do
		client.keep({ drawn(name) })
	end
	server.kept:remove(ANA)
end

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

	["a request that fails as the files are loaded is tried again, but not where none can go well"] = function()
		for _, one in
			{
				{ problem = "503: not now", fails = 2, there = true, waits = 2 },
				{ problem = "503: not now", fails = 3, there = false, waits = 2 },
				{
					problem = "403: Cannot write to DataStore from studio if API access is not enabled.",
					fails = 1,
					there = false,
					waits = 0,
				},
			}
		do
			local roblox = setup()
			local server = roblox.server("one")
			roblox.data.player_7 = { version = 1, files = { a = "AQID" } }
			local left = one.fails
			roblox.before = function()
				if left > 0 then
					left -= 1
					error(one.problem, 0)
				end
			end
			local files, saving = server.client(ANA).get()
			local what = `{one.fails} times "{one.problem}"`
			assert.equal(text(files), if one.there then { a = "\1\2\3" } else {}, what)
			assert.equal(saving, one.there, what)
			assert.equal(#roblox.waited, one.waits, what)
		end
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

	["the copies of saves go before a save is refused"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		client.get()
		local function save(name: string, size: number)
			-- As upstream writes one: what was there becomes its copy.
			local before = server.kept.shelves[ANA].files[`saves/{name}.msav`]
			local changes: { any } = { { name = `saves/{name}.msav`, bytes = buffer.create(size) } }
			if before ~= nil then
				table.insert(changes, { name = `saves/{name}.msav-backup.msav`, bytes = before })
			end
			client.keep(changes)
		end
		local function names(): { string }
			local out = {}
			for name in server.kept.shelves[ANA].files do
				table.insert(out, name)
			end
			table.sort(out)
			return out
		end
		server.Kept.MOST = 4500
		client.keep({ { name = "saves/my-backup.notes/a", bytes = buffer.create(10) } })
		save("a", 600)
		save("b", 600)
		save("a", 610)
		save("b", 610)
		assert.equal(#names(), 5)
		-- There is no room for a third with both copies.
		save("c", 600)
		assert.equal(server.refused, {})
		assert.equal(
			names(),
			{ "saves/a.msav", "saves/b.msav", "saves/b.msav-backup.msav", "saves/c.msav", "saves/my-backup.notes/a" }
		)
		save("d", 600)
		assert.equal(
			names(),
			{ "saves/a.msav", "saves/b.msav", "saves/c.msav", "saves/d.msav", "saves/my-backup.notes/a" }
		)
		-- A copy that has no room itself is none that the player has to hear of.
		save("a", 620)
		assert.equal(#names(), 5)
		assert.equal(server.refused, {})
		local shelf = server.kept.shelves[ANA]
		assert.equal(buffer.len(shelf.files["saves/a.msav"]), 620)
		local size = 0
		for name, file in shelf.files do
			size += server.world.load("roblox/server/Store").sizeOf(name, file)
		end
		assert.equal({ shelf.size, shelf.count }, { size, 5 })
		-- Without any of them there is no more to be had, and nothing is lost for it.
		save("e", 3000)
		assert.equal(server.refused, { "saves/e.msav" })
		assert.equal(#names(), 5)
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

	["what a machine sends can't keep the server busy"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local kept = server.kept
		local Frames = server.world.load("roblox/shared/Frames")
		local KeptFiles = server.world.load("roblox/shared/KeptFiles")
		local Plain = server.world.load("roblox/shared/Plain")
		-- How many changes were read, as they are what takes the time.
		local read = 0
		local change = KeptFiles.change
		function KeptFiles.change(packet: buffer): any
			read += 1
			return change(packet)
		end

		-- One event of all the bytes that a player has: two million packets with nothing in them.
		server.client(ANA).get()
		kept:take(ANA, buffer.create(server.Kept.BYTES))
		assert.equal({ read, server.refused } :: any, { 0, { "all" } } :: any)

		-- The smallest changes there are, in chunks like any other.
		local bo = { UserId = 8, Name = "bo" }
		server.client(bo).get()
		local changes = {}
		for i = 1, 20000 do
			changes[i] = { name = "a" }
		end
		local chunks = KeptFiles.packChanges(changes)
		assert.truthy(#chunks * Frames.CHUNK < server.Kept.BYTES)
		for _, chunk in chunks do
			kept:take(bo, chunk)
		end
		assert.truthy(read > 1000 and read <= server.Kept.BYTES / server.Kept.CHANGE, tostring(read))
		assert.equal(server.refused, { "all", "all" })

		-- Tables in a change, which could be millions.
		local cy = { UserId = 9, Name = "cy" }
		server.client(cy).get()
		for _, one in { { "a" }, { name = "a", more = { 1 } }, { name = "a", more = { x = {} } }, {} } :: { any } do
			for _, chunk in Frames.stream({ Plain.encode(one) }) do
				kept:take(cy, chunk)
			end
		end
		assert.equal(kept.shelves[cy].count, 0)
		assert.equal(#server.refused, 2)
	end,

	["as many files as a player may keep can come at once"] = function()
		local server = setup().server("one")
		local client = server.client(ANA)
		client.get()
		local changes = {}
		for i = 1, server.Kept.MOST_FILES do
			changes[i] = { name = `saves/{i}.msav`, bytes = buffer.create(2900) }
		end
		client.keep(changes)
		-- And all of them change.
		client.keep(changes)
		assert.equal(server.refused, {})
		assert.equal(server.kept.shelves[ANA].count, server.Kept.MOST_FILES)
	end,

	["without a limit of the place's nobody is asked, and schematics are files like any other"] = function()
		local roblox = setup()
		local server = roblox.server("one")
		local client = server.client(ANA)
		assert.equal(select("#", client.get()), 4)
		assert.equal((select(4, client.get())), nil)
		client.keep({ drawn("a"), drawn("b") })
		assert.equal(server.kept.shelves[ANA].count, 2)
		assert.equal(client.more(1), nil)
		-- Nor does one count for whom nothing is kept.
		local broken = setup()
		function broken.before()
			error("no answer", 0)
		end
		local it = limited(broken, 1)
		local _, saving, _, most = it.client.get()
		assert.equal({ saving, most, it.asked } :: any, { false, nil, 0 } :: any)
		assert.equal(it.client.more(1), nil)
	end,

	["more room that a player gets in their visit counts at once"] = function()
		local it = limited(setup(), 2)
		local _, saving, _, most = it.client.get()
		assert.equal({ saving, most } :: any, { true, 2 } :: any)
		assert.equal(it.asked, 1)
		it.client.keep({ drawn("a") })
		it.client.keep({ drawn("b"), { name = "settings.bin", bytes = bytes(5, 1) } })
		it.client.keep({ drawn("a", "a again") })
		assert.equal({ it.asked, #it.server.refused }, { 1, 0 })
		-- One more is one too many, until the place says otherwise.
		assert.equal(it.client.more(1), 2)
		assert.equal(it.client.more(0), 2)
		assert.equal({ it.asked, it.full } :: any, { 2, { "2 of 2" } } :: any)
		it.may = 3
		assert.equal(it.client.more(1), 3)
		assert.equal(it.told, { 3 })
		it.client.keep({ drawn("c") })
		assert.equal(it.has(), "a b c")
		assert.equal({ it.asked, #it.server.refused }, { 3, 0 })
		-- Also for one that is simply sent.
		it.may = 4
		it.client.keep({ drawn("d") })
		assert.equal({ it.has(), it.asked } :: any, { "a b c d", 4 } :: any)
		-- No limit any more, and nobody is asked again.
		it.may = nil
		it.client.keep({ drawn("e") })
		it.client.keep({ drawn("f") })
		assert.equal({ it.has(), it.asked } :: any, { "a b c d e f", 5 } :: any)
		assert.equal(it.told, { 3, 4, "none" } :: any)
		assert.equal(it.full, { "2 of 2" })
	end,

	["who has more than they may keeps them all, and adds and changes none"] = function()
		local roblox = setup()
		visited(roblox, { "a", "b", "c", "d" })
		local it = limited(roblox, 2)
		local files, _, _, most = it.client.get()
		assert.equal(files["schematics/d.msch"] ~= nil, true)
		assert.equal({ most, it.has() } :: any, { 2, "a b c d" } :: any)
		it.client.keep({ drawn("a", "changed") })
		it.client.keep({ drawn("e") })
		it.client.keep({ erased("d"), drawn("e") })
		assert.equal(it.server.refused, {
			"schematics/a.msch of 2",
			"schematics/e.msch of 2",
			"schematics/e.msch of 2",
		})
		assert.equal(it.full, { "4 of 2", "4 of 2", "3 of 2" })
		assert.equal(it.client.more(0), 2)
		-- What was deleted is, and nothing else.
		assert.equal(it.has(), "a b c")
		assert.equal(buffer.tostring(it.server.kept.shelves[ANA].files["schematics/a.msch"]), "a")
		-- Everything else is kept as ever.
		it.client.keep({ { name = "settings.bin", bytes = bytes(5, 1) } })
		assert.equal(it.server.kept.shelves[ANA].files["settings.bin"] ~= nil, true)
		-- Within the limit again they may change them, and one below it add one.
		it.client.keep({ erased("c"), drawn("a", "changed") })
		assert.equal(buffer.tostring(it.server.kept.shelves[ANA].files["schematics/a.msch"]), "changed")
		it.client.keep({ erased("b") })
		it.client.keep({ drawn("e") })
		assert.equal(it.has(), "a e")
		assert.equal(#it.server.refused, 3)
		it.server.kept:remove(ANA)
		assert.equal(roblox.data.player_7.files["schematics/c.msch"], nil)
		assert.truthy(roblox.data.player_7.files["schematics/e.msch"] ~= nil)
	end,

	["a client that sends more than it may gains nothing"] = function()
		local roblox = setup()
		local it = limited(roblox, 3)
		it.client.get()
		local many = {}
		for i = 1, 50 do
			many[i] = drawn(`s{i + 10}`)
		end
		table.insert(many, { name = "maps/a.msav", bytes = bytes(3, 1) })
		it.client.keep(many)
		assert.equal(it.has(), "s11 s12 s13")
		assert.equal(it.server.kept.shelves[ANA].count, 4)
		-- All that is said of it is one word, to them and to the place.
		assert.equal(it.server.refused, { "schematics/s14.msch of 3" })
		assert.equal(it.full, { "3 of 3" })
		-- However often it tries, the place isn't asked for ever.
		for i = 1, 100 do
			it.client.keep({ drawn(`t{i}`) })
			it.client.more(1)
			it.client.more("x")
		end
		assert.equal(it.has(), "s11 s12 s13")
		assert.equal(it.asked, 1 + it.server.Kept.ASKS)
		assert.equal(#it.full, it.server.Kept.ASKS)
		-- Later it is again.
		roblox.now += 5
		it.may = 4
		it.client.keep({ drawn("late") })
		assert.equal(it.has(), "late s11 s12 s13")
	end,

	["at the limit one can take another's place, and another name, in any order"] = function()
		local roblox = setup()
		visited(roblox, { "a", "b", "c" })
		local it = limited(roblox, 3)
		it.client.get()
		it.client.keep({ drawn("d"), erased("a") })
		assert.equal(it.has(), "b c d")
		it.client.keep({ erased("b"), drawn("e") })
		assert.equal(it.has(), "c d e")
		-- Renamed.
		it.client.keep({ drawn("a", "c"), erased("c") })
		assert.equal(it.has(), "a d e")
		-- The last word on each counts.
		it.client.keep({ drawn("f"), erased("f"), erased("d"), drawn("d", "again"), drawn("g"), erased("g") })
		assert.equal(it.has(), "a d e")
		assert.equal(buffer.tostring(it.server.kept.shelves[ANA].files["schematics/d.msch"]), "again")
		assert.equal({ it.asked, #it.server.refused }, { 1, 0 })

		-- Over the limit a name is a change too, but it costs nobody a schematic.
		it.may = 1
		it.client.more(1)
		it.client.keep({ erased("d"), drawn("z", "again"), erased("e") })
		assert.equal(it.has(), "a d")
		assert.equal(it.server.refused, { "schematics/z.msch of 1" })
	end,

	["a machine sends what is gone first, so that the rest has room in whatever pieces it comes"] = function()
		local roblox = setup()
		visited(roblox, { "z" })
		local it = limited(roblox, 1)
		local kept = it.client.get()
		local HostFiles = it.server.world.load("roblox/client/host/HostFiles")
		local files = HostFiles.new(kept)
		assert.equal(files:count("schematics/"), 1)
		-- More than one event takes.
		files.system.write("/data/schematics/a.msch", bytes(200000, 1))
		assert.equal(files:count("schematics/"), 2)
		files.system.delete("/data/schematics/z.msch")
		files.system.write("/data/settings.bin", bytes(3, 1))
		assert.equal(files:count("schematics/"), 1)
		it.client.keep(files:changes())
		assert.equal({ it.has(), it.asked } :: any, { "a", 1 } :: any)
		assert.equal(it.server.refused, {})
	end,

	["a mostSchematics that fails is a warning, and its last answer counts"] = function()
		local roblox = setup()
		visited(roblox, { "a", "b" })
		local it = limited(roblox, "fails", function(place): any
			if place.may == "fails" then
				error("no answer", 0)
			end
			return place.may
		end)
		-- None yet: no limit, but the place is asked again for the next one.
		assert.equal((select(4, it.client.get())), false)
		it.client.keep({ drawn("c") })
		assert.equal({ it.has(), it.asked } :: any, { "a b c", 2 } :: any)
		assert.equal(it.client.more(1), false)
		it.may = 3
		assert.equal(it.client.more(1), 3)
		it.may = "fails"
		it.client.keep({ drawn("d") })
		assert.equal(it.has(), "a b c")
		assert.equal(it.told, { 3 })
		assert.equal(#it.server.world.warnings, 4)
		assert.truthy(string.find(it.server.world.warnings[4], "the place's mostSchematics failed: no answer", 1, true))
		-- What is no number of schematics is no answer.
		roblox.now += 1000
		for _, answer in { -1, 2.5, 0 / 0, math.huge, "4", true } :: { any } do
			it.may = answer
			it.client.keep({ drawn("d") })
		end
		assert.equal(it.has(), "a b c")
		assert.equal(#it.server.world.warnings, 10)
		assert.truthy(string.find(it.server.world.warnings[10], "returns a whole number or nil, not true", 1, true))
		-- None at all is one.
		it.may = 0
		it.client.keep({ drawn("d") })
		assert.equal(it.server.refused[#it.server.refused], "schematics/d.msch of 0")
	end,

	["while mostSchematics has no answer only the schematics wait, in their order, and not for long"] = function()
		local roblox: any = setup()
		local slow: { thread } = {}
		local it = limited(roblox, 1, function(): any
			table.insert(slow, coroutine.running())
			return coroutine.yield()
		end)
		-- Nobody's files wait for it.
		assert.equal({ select(2, it.client.get()) }, { true, false, false })
		local kept = it.server.kept
		function roblox.meanwhile()
			coroutine.yield()
		end
		local function aside(run: () -> ()): thread
			local thread = coroutine.create(run)
			assert.truthy(coroutine.resume(thread))
			return thread
		end
		local function keeps(changes: { any }): thread
			return aside(function()
				it.client.keep(changes)
			end)
		end
		local first = keeps({ drawn("a"), { name = "settings.bin", bytes = bytes(5, 1) } })
		assert.equal({ it.has(), kept.shelves[ANA].count } :: any, { "", 1 } :: any)
		keeps({ drawn("b") })
		keeps({ erased("a") })
		-- The first question is answered.
		assert.truthy(coroutine.resume(slow[1], 1))
		assert.truthy(coroutine.resume(first))
		assert.equal({ it.has(), it.asked } :: any, { "b", 1 } :: any)
		assert.equal(it.told, { 1 })

		-- One that isn't is waited for 5 seconds, by whoever asks.
		local answer: any = "none"
		local asks = aside(function()
			answer = it.client.more(1)
		end)
		local second = keeps({ drawn("c") })
		assert.equal(it.asked, 2)
		local began = roblox.now
		while coroutine.status(asks) ~= "dead" or coroutine.status(second) ~= "dead" do
			for _, thread in { asks, second } do
				if coroutine.status(thread) ~= "dead" then
					assert.truthy(coroutine.resume(thread))
				end
			end
			assert.truthy(roblox.now - began < 20)
		end
		assert.equal({ answer, it.has() } :: any, { 1, "b" } :: any)
		-- It is asked anew then, and whatever comes last from it counts, not what comes late.
		local third = keeps({ drawn("d") })
		assert.equal(it.asked, 3)
		assert.truthy(coroutine.resume(slow[3], 2))
		assert.truthy(coroutine.resume(third))
		assert.truthy(coroutine.resume(slow[2], 9))
		assert.equal({ it.has(), kept.shelves[ANA].most } :: any, { "b d", 2 } :: any)

		-- Who leaves meanwhile has it decided before the last save.
		local last = keeps({ drawn("e") })
		local leaving = aside(function()
			kept:leave(ANA)
		end)
		assert.truthy(coroutine.resume(slow[4], 3))
		assert.truthy(coroutine.resume(last))
		assert.truthy(coroutine.resume(leaving))
		assert.equal(coroutine.status(leaving), "dead")
		assert.truthy(roblox.data.player_7.files["schematics/e.msch"] ~= nil)
		assert.equal(roblox.data.player_7.holder, nil)
		-- They hear nothing any more.
		assert.equal(it.told, { 1, 2 })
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
