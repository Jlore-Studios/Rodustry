--!strict
-- Rodustry: original file (GPL-3.0).
-- A server that is found early (roblox/server, the option `early`): the players' games load while its first world is made, and whoever asks for
-- that world meanwhile is in it as soon as it is there.

local assert = require("../assert")
local Core = require("../../src/core/arc/Core")
local hosted = require("./hosted")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local setup = hosted.setup

local function options(): any
	return { rounds = hosted.options, early = true, straight = true, name = "Early" }
end

-- Starts it in a thread of its own, as a place's script does. Returns whether that is over, and why it went wrong.
local function starting(it: hosted.Hosted, with: any): () -> (boolean, string?)
	local done, problem = false, nil :: string?
	local thread = coroutine.create(function()
		local ok, why = pcall(it.start, with)
		done, problem = true, if ok then nil else tostring(why)
	end)
	assert.truthy(coroutine.resume(thread))
	return function(): (boolean, string?)
		return done, problem
	end
end

local function finish(it: hosted.Hosted, over: () -> (boolean, string?)): (number, string?)
	local beats = 0
	while not over() do
		it.beat(1)
		beats += 1
		assert.truthy(beats < 10000, "it is never done")
	end
	local _, problem = over()
	return beats, problem
end

-- What a machine's client asks for first: its player's files. Returns the answers, or nil while the server owes them.
local function files(it: hosted.Hosted, machine: any): () -> { any }?
	local answers: any = nil
	local thread = coroutine.create(function()
		answers = table.pack(it.place.functions.RodustryKept.OnServerInvoke(machine.player, 1))
	end)
	assert.truthy(coroutine.resume(thread))
	return function(): { any }?
		return answers
	end
end

local function names(server: any): { string }
	local out = {}
	for _, player in server:players() do
		table.insert(out, player.name)
	end
	return out
end

-- With time that passes, the server rests in the middle of making the world. What Lune has yet to load would have it wait too, so that is
-- loaded first.
local function slow(body: (it: hosted.Hosted) -> ()): () -> ()
	return function()
		setup(function(it)
			local server = it.start(options())
			it.enter("before")
			it.beat(2)
			server:stop()
		end)
		setup(function(it)
			it.look = 0.03
			body(it)
		end)
	end
end

return keep({ Core, Vars }, {
	["a client has its files before the first world is there, and is in the world two beats after it is"] = slow(
		function(it)
			local over = starting(it, options())
			assert.equal((over()), false)
			-- Without a beat: all that a client's loading needs of the server.
			assert.truthy(it.place.functions.RodustryKept ~= nil)
			assert.equal(it.place.said.straight, true)
			assert.equal(it.place.remotes.About:GetAttribute("Making"), true)
			local ana = it.place.machine("ana")
			assert.truthy(files(it, ana)() ~= nil)
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			assert.truthy(finish(it, over) > 10)
			it.look = 0
			assert.equal(it.place.remotes.About:GetAttribute("Making"), false)
			it.beat(2)
			assert.equal(names(it.server), { "ana" })
			assert.truthy(#ana.packets > 0)
		end
	),

	["without it nothing is there until the world is"] = slow(function(it)
		local with = options()
		with.early = nil
		local over = starting(it, with)
		assert.equal({ (over()), next(it.place.functions) } :: { any }, { false } :: { any })
		finish(it, over)
		assert.truthy(it.place.functions.RodustryKept ~= nil)
	end),

	["what makes no sense in what they send meanwhile is no fault of the start"] = slow(function(it)
		local over = starting(it, options())
		local bad = it.place.machine("bad")
		it.place.remotes.Intents.OnServerEvent:fire(bad.player, buffer.fromstring("no intent"))
		it.enter("ana")
		local _, problem = finish(it, over)
		assert.equal(problem, nil)
		it.look = 0
		it.beat(2)
		assert.equal(names(it.server), { "ana" })
	end),

	["who leaves meanwhile isn't in the world, and their files are let go"] = slow(function(it)
		local with = options()
		with.store = it.Server.dataStore()
		local over = starting(it, with)
		local ana = it.enter("ana")
		files(it, ana)
		local _, kept = next(it.data)
		assert.equal(kept.holder, "this server")
		it.leave(ana)
		finish(it, over)
		it.look = 0
		it.beat(5)
		assert.equal(names(it.server), {})
		_, kept = next(it.data)
		assert.equal(kept.holder, nil)
	end),

	["after a first world that can't be, those who came are in the next start's"] = slow(function(it)
		local bad = options()
		function bad.rounds(): any
			local made = hosted.options()
			made.map.blocks = { { block = "no such", x = 1, y = 1 } }
			return made
		end
		local over = starting(it, bad)
		it.enter("ana")
		local _, problem = finish(it, over)
		assert.truthy(string.find(tostring(problem), "no such", 1, true), problem)
		assert.equal(it.place.remotes.About:GetAttribute("Making"), true)
		local remote = it.place.functions.RodustryKept
		finish(it, starting(it, options()))
		it.look = 0
		assert.truthy(rawequal(it.place.functions.RodustryKept, remote), "they are the ones that ana has")
		it.beat(2)
		assert.equal(names(it.server), { "ana" })
	end),

	["a server that closes before its first world is there saves the players' files"] = slow(function(it)
		local with = options()
		with.store = it.Server.dataStore()
		starting(it, with)
		files(it, it.place.machine("ana"))
		local _, kept = next(it.data)
		assert.equal(kept.holder, "this server")
		assert.equal(#it.closing, 1)
		assert.truthy(coroutine.resume(coroutine.create(it.closing[1])))
		it.beat(10)
		_, kept = next(it.data)
		assert.equal(kept.holder, nil)
	end),

	["a world that is only looked at can't be early"] = function()
		setup(function(it)
			assert.errors(function()
				it.start({ backdrop = true, early = true })
			end, "not for a backdrop")
			assert.equal(next(it.place.functions), nil)
		end)
	end,
})
