--!strict
-- Rodustry: original file (GPL-3.0).
-- The server as a program of its own (roblox/messages) for the specs, and a place that has it by messages alone.

local assert = require("../assert")
local host = require("./host")
local hosted = require("./hosted")

local messaging = {}

type Hosted = hosted.Hosted

export type Place = {
	-- Ask:Invoke, and what it answers.
	try: (what: any, ...any) -> ...any,
	-- The same for what can be: errors if it can't.
	ask: (what: string, ...any) -> ...any,
	-- What was told, in order.
	told: { { any } },
	-- What the place answers, by question. Its players are user ids.
	answers: { [string]: (userId: number, ...any) -> ...any },
	players: { [number]: any },
	-- What a place's script finds in the folder.
	folder: any,
	-- Ask's own function, past the test's copies.
	raw: (what: any, ...any) -> ...any,
	enter: (name: string, id: number?) -> any,
}

-- What becomes of a value on its way through a BindableFunction or a BindableEvent: tables are copies, without their
-- metatables. Roblox would lose half of a table that is a list and has names too, and it does let a function through.
local function sent(value: any): any
	if type(value) == "buffer" then
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy
	elseif type(value) ~= "table" then
		assert.truthy(type(value) ~= "function" and type(value) ~= "userdata", `a {type(value)} isn't data`)
		return value
	end
	local out, count = {}, 0
	for key, inner in value do
		out[key] = sent(inner)
		count += 1
	end
	assert.truthy(#value == 0 or #value == count, "a table is a list or has names, not both")
	return out
end

local function allSent(...: any): ...any
	local values = table.pack(...)
	for i = 1, values.n do
		values[i] = sent(values[i])
	end
	return table.unpack(values, 1, values.n)
end

-- Loads the program, and gives the place its end.
function messaging.begin(it: Hosted): Place
	local world = it.place.server
	local made: { any } = {}
	function world.makers.BindableFunction(): any
		local one: any = {}
		function one.Invoke(_self: any, ...: any): ...any
			return allSent(one.OnInvoke(allSent(...)))
		end
		table.insert(made, one)
		return one
	end
	local self: any = { told = {}, answers = {}, players = {} }
	function world.makers.BindableEvent(): any
		local one: any = { Event = host.signal() }
		function one.Fire(_self: any, ...: any)
			table.insert(self.told, { allSent(...) })
			one.Event:fire(allSent(...))
		end
		table.insert(made, one)
		return one
	end
	function world.services.Players.GetPlayerByUserId(_self: any, userId: number): any
		return self.players[userId]
	end
	world.load("roblox/messages/server.server")
	assert.equal({ made[1].Name, made[2].Name, made[3].Name }, { "Ask", "Question", "Told" })
	local folder = world.services.ServerStorage:FindFirstChild("RodustryMessages")
	assert.truthy(folder ~= nil and made[1].Parent == folder and made[3].Parent == folder)
	made[2].OnInvoke = function(what: string, ...: any): ...any
		return self.answers[what](...)
	end
	self.raw = made[1].OnInvoke
	self.folder = { Ask = made[1], Question = made[2], Told = made[3] }
	function self.try(...: any): ...any
		return made[1]:Invoke(...)
	end
	function self.ask(...: any): ...any
		local answer = table.pack(made[1]:Invoke(...))
		assert.equal({ answer[1], if answer[1] then nil else answer[2] } :: any, { true })
		return table.unpack(answer, 2, answer.n)
	end
	function self.enter(name: string, id: number?): any
		local machine = it.place.machine(name, nil, id)
		self.players[machine.player.UserId] = machine.player
		machine.link:enter({})
		machine.link:send({ type = "connectConfirm" })
		return machine
	end
	return self
end

return messaging
