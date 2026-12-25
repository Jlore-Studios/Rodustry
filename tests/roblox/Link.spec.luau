--!strict
-- Rodustry: original file (GPL-3.0).
-- The Roblox layer's network half: snapshots in pieces, the rate limit, the text filter, and both ends of the remotes
-- joined to each other (tests/roblox/host.luau). What the remotes carry is Wire.spec's.

local assert = require("../assert")
local host = require("./host")
local Frames = require("../../roblox/shared/Frames")
local Pieces = require("../../roblox/shared/Pieces")
local Plain = require("../../roblox/shared/Plain")
local Rand = require("../../src/core/arc/math/Rand")
local RateLimit = require("../../roblox/shared/RateLimit")

local function bytes(size: number, seed: number): buffer
	local rand = Rand.new(seed)
	local out = buffer.create(size)
	for i = 0, size - 1 do
		buffer.writeu8(out, i, rand:randomInt(0, 255))
	end
	return out
end

local function signal(): any
	local self: any = { listeners = {} }
	function self.Connect(_self: any, fn: any): any
		table.insert(self.listeners, fn)
		return { Disconnect = function() end }
	end
	function self.fire(...: any)
		for _, fn in self.listeners do
			fn(...)
		end
	end
	return self
end

-- What a client reads there of the way in and out.
local function said(storage: any): any
	local client = host.new()
	client.services.ReplicatedStorage = {
		WaitForChild = function(_self: any, name: string): any
			return storage:FindFirstChild(name)
		end,
	}
	return client.load("roblox/shared/Remotes").said()
end

return {
	["a snapshot in pieces is whole again in any order"] = function()
		local rand = Rand.new(4)
		local joiner = Pieces.Joiner.new()
		for number, size in { 0, 1, 891, 892, 893, 1784, 1785, 20000 } do
			local snapshot = bytes(size, number)
			local pieces = Pieces.cut(number, snapshot)
			assert.equal(#pieces, math.max(1, math.ceil(size / 892)), tostring(size))
			for _, piece in pieces do
				assert.truthy(buffer.len(piece) <= Pieces.MOST_BYTES)
			end
			for i = #pieces, 2, -1 do
				local j = rand:randomInt(1, i)
				pieces[i], pieces[j] = pieces[j], pieces[i]
			end
			for i, piece in pieces do
				local whole, got = joiner:add(piece)
				if i < #pieces then
					assert.equal(whole, nil)
					-- One that comes twice adds nothing.
					assert.equal(joiner:add(piece), nil)
				else
					assert.equal(got, number)
					assert.equal(buffer.tostring(whole :: buffer), buffer.tostring(snapshot), tostring(size))
				end
			end
		end
	end,

	["a snapshot that lost a piece is given up for a newer one, and an old one is dropped"] = function()
		local joiner = Pieces.Joiner.new()
		local first, second, third =
			Pieces.cut(1, bytes(2000, 1)), Pieces.cut(2, bytes(2000, 2)), Pieces.cut(3, bytes(9, 3))
		joiner:add(first[1])
		joiner:add(second[1])
		joiner:add(second[2])
		assert.equal(select(2, joiner:add(second[3])), 2)
		-- The first can't come back, and what it had is forgotten.
		assert.equal(joiner:add(first[2]), nil)
		assert.equal(joiner:add(first[3]), nil)
		assert.equal(next(joiner.partial), nil)
		assert.equal(joiner:add(second[1]), nil)
		assert.equal(select(2, joiner:add(third[1])), 3)
		-- A newer one half here survives an older one that becomes whole.
		local fifth, fourth = Pieces.cut(5, bytes(1000, 5)), Pieces.cut(4, bytes(9, 4))
		joiner:add(fifth[1])
		assert.equal(select(2, joiner:add(fourth[1])), 4)
		assert.equal(select(2, joiner:add(fifth[2])), 5)
	end,

	["numbers wrap around, and pieces that make no sense are dropped"] = function()
		local joiner = Pieces.Joiner.new()
		assert.equal(select(2, joiner:add(Pieces.cut(4294967295, bytes(3, 1))[1])), 4294967295)
		assert.equal(select(2, joiner:add(Pieces.cut(4294967296, bytes(3, 1))[1])), 0)
		assert.equal(joiner:add(Pieces.cut(4294967295, bytes(3, 1))[1]), nil)
		assert.equal(joiner:add(buffer.create(7)), nil)
		-- Up to half of all numbers ahead is newer, and the rest is older.
		local far = Pieces.Joiner.new()
		far:add(Pieces.cut(5, bytes(3, 1))[1])
		assert.equal(far:add(Pieces.cut(5 + 2147483648, bytes(3, 1))[1]), nil)
		assert.equal(select(2, far:add(Pieces.cut(5 + 2147483647, bytes(3, 1))[1])), 5 + 2147483647)
		-- An index past the count, and a count that changed.
		local bad = Pieces.cut(9, bytes(3, 1))[1]
		buffer.writeu16(bad, 4, 1)
		assert.equal(joiner:add(bad), nil)
		local two = Pieces.cut(10, bytes(1000, 1))
		joiner:add(two[1])
		buffer.writeu16(two[2], 6, 3)
		assert.equal(joiner:add(two[2]), nil)
		assert.errors(function()
			Pieces.cut(1, buffer.create(65535 * 892 + 1))
		end, "too large")
	end,

	["a player may send a burst, then a steady rate"] = function()
		local limit = RateLimit.new(3, 2)
		for _ = 1, 3 do
			assert.equal(limit:take("a", 1, 10), true)
		end
		assert.equal(limit:take("a", 1, 10), false)
		-- Another has their own.
		assert.equal(limit:take("b", 3, 10), true)
		assert.equal(limit:take("a", 1, 10.4), false)
		assert.equal(limit:take("a", 1, 10.5), true)
		assert.equal(limit:take("a", 1, 10.5), false)
		-- It never holds more than a burst, and a clock that steps back takes nothing away.
		assert.equal(limit:take("a", 4, 1000), false)
		assert.equal(limit:take("a", 2, 990), true)
		assert.equal(limit:take("a", 1, 990), true)
		assert.equal(limit:take("a", 1, 990), false)
		limit:forget("a")
		assert.equal(limit:take("a", 3, 990), true)
		-- What was drained past the bottom has to come in first.
		limit:drain("a", 4, 990)
		assert.equal(limit:take("a", 1, 992), false)
		assert.equal(limit:take("a", 1, 992.5), true)
		limit:drain("new", 5, 0)
		assert.equal(limit:take("new", 1, 1), false)
		assert.equal(limit:take("new", 1, 1.5), true)
	end,

	["the buckets of players who left go once they are full again"] = function()
		local limit = RateLimit.new(3, 2)
		local function buckets(): number
			local many = 0
			for _ in limit.buckets do
				many += 1
			end
			return many
		end
		assert.equal(limit:take("spent", 3, 0), true)
		limit:drain("deep", 1000, 0)
		for i = 1, 198 do
			assert.equal(limit:take(i, 1, 0), true)
		end
		assert.equal(buckets(), 200)
		-- All but two are full by now, and one that isn't is as it was.
		assert.equal(limit:take("new", 1, 1), true)
		assert.equal(buckets(), 3)
		assert.equal(limit:take("spent", 3, 1), false)
		assert.equal(limit:take("spent", 2, 1), true)
		-- When nobody's is full, all stay.
		for i = 1, 1000 do
			limit:take(i, 3, 1)
		end
		assert.equal(buckets(), 1003)
		limit:forget("nobody")
		limit:forget("new")
		assert.equal(buckets(), 1002)
		assert.equal(limit.count, 1002)
		-- However long it goes on.
		for i = 1, 100000 do
			limit:take(-i, 1, 2 + i)
		end
		assert.truthy(buckets() <= 410, tostring(buckets()))
	end,

	["a text is filtered for its reader, and hidden when it can't be"] = function()
		local world = host.new()
		local asked = {}
		local broken = false
		world.services.TextService = {
			FilterStringAsync = function(_self: any, text: string, author: number, context: any): any
				table.insert(asked, `{text} {author} {context.Name}`)
				if broken then
					error("the service is down")
				end
				return {
					GetNonChatStringForUserAsync = function(_result: any, reader: number): string
						return `{string.gsub(text, "bad", "###")} for {reader}`
					end,
					GetNonChatStringForBroadcastAsync = function(): string
						return `{string.gsub(text, "bad", "###")} for all`
					end,
				}
			end,
		}
		local TextFilter = world.load("roblox/server/TextFilter")
		local filter = TextFilter.new()
		assert.equal(filter:forReader("a bad word", 1, 2), "a ### word for 2")
		-- The same text for another reader asks Roblox once.
		assert.equal(filter:forReader("a bad word", 1, 3), "a ### word for 3")
		assert.equal(#asked, 1)
		filter:forReader("a bad word", 4, 3)
		assert.equal(table.concat(asked, "; "), "a bad word 1 PublicChat; a bad word 4 PublicChat")
		-- Another text by the same player never gets the last one's result.
		assert.equal(filter:forReader("a bad day", 4, 3), "a ### day for 3")
		assert.equal(asked[3], "a bad day 4 PublicChat")
		assert.equal(filter:forAll("a bad day", 4), "a ### day for all")
		assert.equal(#asked, 3)
		broken = true
		assert.equal(filter:forReader("another", 1, 2), TextFilter.HIDDEN)
		assert.equal(filter:forAll("another", 1), nil)
		assert.equal(filter:forAll(" ", 1), " ")
		-- Blank text has nothing to filter.
		assert.equal(filter:forReader("  ", 1, 2), "  ")
		assert.equal(filter:forReader("", 1, 2), "")
		assert.equal(#asked, 5)
		-- A host's own hook, and one that gives nothing.
		assert.equal(
			TextFilter.new(function(text: string)
				return string.upper(text)
			end):forReader("hi", 1, 2),
			"HI"
		)
		assert.equal(
			TextFilter.new(function()
				return nil :: any
			end):forReader("hi", 1, 2),
			TextFilter.HIDDEN
		)
	end,

	["intents reach the server when they are well formed and not too many, and what it sends reaches the player"] = function()
		local server, client = host.new(), host.new()
		-- One set of events, whose two ends are the two hosts'.
		local remotes: any = {}
		for _, name in { "Intents", "Events", "Packets", "Snapshots" } do
			local toServer, toClient = signal(), signal()
			remotes[name] = {
				OnServerEvent = toServer,
				OnClientEvent = toClient,
				FireClient = function(_self: any, player: any, ...: any)
					if player == "me" then
						toClient.fire(...)
					end
				end,
				FireServer = function(_self: any, ...: any)
					toServer.fire("me", ...)
				end,
			}
		end
		remotes.About = host.about()
		server.load("roblox/shared/Remotes").create = function(): any
			return remotes
		end
		client.load("roblox/shared/Remotes").wait = function(): any
			return remotes
		end
		local leaving = signal()
		server.services.Players = { PlayerRemoving = leaving }

		local now, got = 0, {}
		local last: buffer
		local Link = server.load("roblox/server/Link")
		local link = Link.new(function(player: any, intent: buffer)
			table.insert(got, `{player} {buffer.len(intent)}`)
			last = intent
		end, function(): number
			return now
		end)
		local packets, events = {}, {}
		local mine: any
		local me = host.attributed({})
		client.services.Players = { LocalPlayer = me }
		mine = client.load("roblox/client/Link").new(function(packet: buffer)
			table.insert(packets, buffer.tostring(packet))
			if buffer.len(packet) == 13 then
				mine:leave()
			end
		end, {
			chat = function(data: any)
				table.insert(events, data)
			end,
		})

		-- What the server says of itself, once it has.
		assert.equal(mine:about(), nil)
		assert.equal(mine:interval(), 0)
		link:about(bytes(40, 6), 250)
		assert.equal(mine:interval(), 250)
		assert.equal(mine:making(), false)
		link:making(true)
		assert.equal(mine:making(), true)
		link:making(false)
		assert.equal(mine:making(), false)
		assert.equal(mine:held(), false)
		me:SetAttribute("RodustryHeld", true)
		assert.equal(mine:held(), true)
		me:SetAttribute("RodustryHeld", nil)
		assert.equal(buffer.tostring(mine:about()), buffer.tostring(bytes(40, 6)))

		local function send(intent: buffer)
			remotes.Intents:FireServer(intent)
		end
		send(bytes(5, 1))
		for _, bad in { "text", 5, {}, false } :: { any } do
			remotes.Intents:FireServer(bad)
		end
		remotes.Intents:FireServer(nil)
		send(buffer.create(Link.MOST_BYTES + 1))
		assert.equal(table.concat(got, "; "), "me 5")
		send(buffer.create(Link.MOST_BYTES))
		assert.equal(#got, 2)
		-- A second one that size goes over what may be sent at once; a while later it may.
		send(buffer.create(Link.MOST_BYTES))
		assert.equal(#got, 2)
		now = 1
		send(buffer.create(Link.MOST_BYTES))
		assert.equal(#got, 3)
		now = 100
		for _ = 1, Link.INTENTS + 10 do
			send(bytes(1, 1))
		end
		assert.equal(#got, 3 + Link.INTENTS)
		-- One who left and came back starts anew.
		leaving.fire("me")
		send(bytes(1, 1))
		assert.equal(#got, 4 + Link.INTENTS)

		mine:send({ type = "tileTap", tile = { x = 1, y = 2 } })
		assert.equal(Plain.decode(last), { type = "tileTap", tile = { x = 1, y = 2 } })

		-- Before the client enters, nothing is for it.
		link:send("me", 1, { { data = bytes(3, 1), reliable = true } })
		assert.equal(#packets, 0)
		mine:enter({ mobile = true, color = "ff0000" })
		assert.equal(Plain.decode(last), { type = "enter", session = 1, mobile = true, color = "ff0000" })
		local ways: { string } = {}
		for _, name in { "Packets", "Snapshots" } do
			remotes[name].OnClientEvent.Connect(nil, function(session: number, data: buffer)
				table.insert(ways, `{name} {session} {buffer.len(data)}`)
			end)
		end
		local big, large = bytes(100000, 6), bytes(1500, 7)
		-- Nobody has to listen for the parts.
		link:send("me", 1, { { data = big, reliable = true } })
		table.clear(packets)
		table.clear(ways)
		local parts: { string } = {}
		mine.onPart = function(have: number, size: number)
			table.insert(parts, `{have} of {size}`)
		end
		local loose = link:send("me", 1, {
			{ data = bytes(20, 1), reliable = false },
			{ data = big, reliable = true },
			{ data = bytes(30, 2), reliable = false },
			{ data = large, reliable = false },
			{ data = bytes(3, 3), reliable = true },
		})
		assert.equal(loose, 20 + 30 + 1500)
		link:send("you", 1, { { data = bytes(3, 1), reliable = true } })
		link:send("me", 2, { { data = bytes(3, 1), reliable = true }, { data = bytes(3, 1), reliable = false } })
		link:send("me", 1, {})
		-- Of the long one its first part is told, and nothing once it is whole.
		assert.equal(parts, { `{Frames.CHUNK - 4} of 100000` })
		-- What is too large for an unreliable event arrives all the same.
		assert.equal(packets, {
			buffer.tostring(big),
			buffer.tostring(large),
			buffer.tostring(bytes(3, 3)),
			buffer.tostring(bytes(20, 1)),
			buffer.tostring(bytes(30, 2)),
		})
		assert.equal(ways, {
			`Packets 1 {Frames.CHUNK}`,
			`Packets 1 {100000 + 1500 + 3 + 12 - Frames.CHUNK}`,
			"Snapshots 1 54",
			"Packets 2 7",
			"Snapshots 2 5",
		})
		-- A packet that has the client leave is the last one it hears, and half a packet is forgotten with its session.
		table.clear(packets)
		link:send("me", 1, { { data = bytes(13, 1), reliable = true }, { data = bytes(3, 1), reliable = true } })
		assert.equal(#packets, 1)
		assert.equal(Plain.decode(last), { type = "leave" })
		mine:enter({})
		assert.equal(Plain.decode(last), { type = "enter", session = 3 })
		remotes.Packets:FireClient("me", 3, bytes(3, 1))
		mine:enter({})
		link:send("me", 4, { { data = bytes(5, 5), reliable = true } })
		assert.equal(packets[2], buffer.tostring(bytes(5, 5)))
		link:event("me", "chat", "hello")
		link:event("me", "nothing", 1)
		assert.equal(table.concat(events, " "), "hello")
		assert.equal(#client.warnings, 1)
	end,

	["the server makes the remotes where a client finds them"] = function()
		local roblox: any = require("@lune/roblox")
		local world = host.new()
		local storage = roblox.Instance.new("ReplicatedStorage")
		world.services.ReplicatedStorage = storage
		local Remotes = world.load("roblox/shared/Remotes")
		local made = Remotes.create()
		assert.equal(made.Intents.ClassName, "RemoteEvent")
		assert.equal(made.Events.ClassName, "RemoteEvent")
		assert.equal(made.Packets.ClassName, "RemoteEvent")
		assert.equal(made.Snapshots.ClassName, "UnreliableRemoteEvent")
		assert.equal({ made.About.ClassName, made.About.Value }, { "StringValue", "" })
		local folder = storage:FindFirstChild("RodustryRemotes")
		for name, remote in made do
			assert.equal(folder:FindFirstChild(name), remote)
		end
		assert.equal(said(storage), { straight = false, leaves = false, menu = nil, paused = nil } :: any)
	end,

	["what a place says of the way in and out is on the folder that a client finds"] = function()
		local roblox: any = require("@lune/roblox")
		for _, one in
			{
				{ straight = true, leaves = true, menu = { "join", "settings" }, paused = { "quit" } },
				{ straight = true, leaves = false, menu = {}, paused = nil },
				{ straight = false, leaves = true, menu = nil, paused = {} },
				{ straight = false, leaves = false, robloxList = true },
			} :: { any }
		do
			local world = host.new()
			local storage = roblox.Instance.new("ReplicatedStorage")
			world.services.ReplicatedStorage = storage
			world.load("roblox/shared/Remotes").create(one)
			assert.equal(said(storage), one)
		end
	end,
}
