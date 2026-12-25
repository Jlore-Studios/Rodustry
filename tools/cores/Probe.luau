--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/cores: what Roblox's Parallel Luau gives and costs, in an otherwise empty place (docs/lanes/parallel.md).
--
--   . tools/env.sh && mkdir -p build && rojo build tools/cores/probe.project.json -o build/Cores.rbxl
--
-- It runs by itself: first on the server, then on the client, under a minute each. Each prints one text, which also stays in an attribute of
-- ReplicatedStorage.CoresProbe: Server and Client. ServerDone and ClientDone say that it is all.
--
-- The questions, in the text's order:
--   many     how many Actors run at the same time, and what the same work takes on one core and on many
--   beside   whether ordinary code runs while an Actor is at work, or the frame waits for it. And an Actor's own code, once it is out of turn
--   trips    how many times a message can go to an Actor and back within one frame
--   message  what a message costs whoever sends it, how long it is under way, and how many frames, by its size
--   other    the same by a SharedTable and by an event, and whether an Actor out of turn can require
--# selene: allow(undefined_variable)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local folder = ReplicatedStorage:WaitForChild("CoresProbe")
local Work = require(folder:WaitForChild("Work") :: any) :: any

local MOST = 32
-- ms of one piece of work, alone.
local PIECE = 8
local ROUNDS = 7
-- Seconds until an answer is given up.
local PATIENCE = 5

type Span = { began: number, ended: number }

local function middle(list: { number }): number
	if #list == 0 then
		return -1
	end
	local sorted = table.clone(list)
	table.sort(sorted)
	return sorted[(#sorted + 1) // 2]
end

local function most(list: { number }): number
	return if #list == 0 then -1 else math.max(table.unpack(list))
end

-- How many of them there were at the same time at most.
local function together(spans: { Span }): number
	local best = 0
	for _, at in spans do
		local count = 0
		for _, other in spans do
			if other.began <= at.began and other.ended > at.began then
				count += 1
			end
		end
		best = math.max(best, count)
	end
	return best
end

return function(where: string, main: Actor, template: Actor)
	local lines: { string } = {}
	local function say(format: string, ...: any)
		table.insert(lines, string.format(format, ...))
		folder:SetAttribute(where, table.concat(lines, "\n"))
	end

	-- When each frame's Heartbeat came, so that a time can be told in frames.
	local beats: { number } = {}
	RunService.Heartbeat:Connect(function()
		table.insert(beats, os.clock())
	end)
	local function beatsBetween(from: number, to: number): number
		local count = 0
		for i = #beats, 1, -1 do
			if beats[i] <= from then
				break
			elseif beats[i] < to then
				count += 1
			end
		end
		return count
	end
	local function wait(done: () -> boolean): boolean
		local began = os.clock()
		while not done() do
			if os.clock() - began > PATIENCE then
				return false
			end
			task.wait()
		end
		return true
	end
	-- Runs it in a Heartbeat, where the game's server has its update.
	local function inBeat(run: () -> ())
		local done = false
		RunService.Heartbeat:Once(function()
			run()
			done = true
		end)
		wait(function()
			return done
		end)
	end

	local round = 0
	local ready = 0
	local spun: { [number]: { Span } } = {}
	local echoed: { [number]: { got: number, back: number, bytes: number } } = {}
	local took: { [number]: number } = {}
	local required: { [number]: { string } } = {}
	local onEcho: ((round: number) -> ())? = nil
	main:BindToMessage("ready", function()
		ready += 1
	end)
	main:BindToMessage("spun", function(of: number, _: number, began: number, ended: number)
		local spans = spun[of] or {}
		spun[of] = spans
		table.insert(spans, { began = began, ended = ended })
	end)
	main:BindToMessage("echoed", function(of: number, got: number, what: any)
		local back = os.clock()
		echoed[of] = { got = got, back = back, bytes = if type(what) == "buffer" then buffer.len(what) else 0 }
		if onEcho ~= nil then
			onEcho(of)
		end
	end)
	main:BindToMessage("took", function(of: number, ms: number)
		took[of] = ms
	end)
	main:BindToMessage("required", function(of: number, known: string, new: string)
		required[of] = { known, new }
	end)

	say(
		"### %s, %s, %s players at most, SignalBehavior %s",
		where,
		if RunService:IsStudio() then "Studio" else `Roblox {game.PlaceVersion}`,
		tostring(Players.MaxPlayers),
		tostring((workspace :: any).SignalBehavior)
	)

	-- The Actors.
	local memory = Stats:GetTotalMemoryUsageMb()
	local began = os.clock()
	local hands: { Actor } = {}
	for id = 1, MOST do
		local hand = template:Clone()
		hand.Name = `CoresHand{id}`
		hand:SetAttribute("Id", id)
		hand.Parent = main.Parent
		table.insert(hands, hand)
	end
	wait(function()
		return ready >= MOST
	end)
	say(
		"%d of %d Actors answer after %.0f ms, and take %.1f MB together",
		ready,
		MOST,
		(os.clock() - began) * 1000,
		Stats:GetTotalMemoryUsageMb() - memory
	)
	task.wait(1)

	local steps = Work.steps(PIECE)
	say("\nmany: pieces of work, one for each Actor. A piece takes %.1f ms alone, %d steps", PIECE, steps)
	say(
		"| Actors | at the same time | ms from the first's beginning to the last's end | one piece, ms | in one Actor after another, ms |"
	)
	say("|---|---|---|---|---|")
	for _, count in { 1, 2, 3, 4, 6, 8, 12, 16, 24, 32 } do
		local wall, piece, sums, same = {}, {}, {}, {}
		for _ = 1, ROUNDS do
			round += 1
			local now = round
			inBeat(function()
				for id = 1, count do
					hands[id]:SendMessage("spin", now, steps)
				end
			end)
			wait(function()
				return spun[now] ~= nil and #spun[now] == count
			end)
			local spans: { Span } = spun[now] or {}
			local first, last, sum = math.huge, -math.huge, 0
			for _, span in spans do
				first, last = math.min(first, span.began), math.max(last, span.ended)
				sum += (span.ended - span.began) * 1000
				table.insert(piece, (span.ended - span.began) * 1000)
			end
			if #spans == count then
				table.insert(wall, (last - first) * 1000)
				table.insert(sums, sum)
				table.insert(same, together(spans))
			end
			task.wait()
		end
		say("| %d | %d | %.1f | %.1f | %.1f |", count, most(same), middle(wall), middle(piece), middle(sums))
	end

	-- Whether anything of the ordinary kind runs within an Actor's 60 ms.
	say("\nbeside: one Actor works for some 60 ms")
	do
		local stamps: { { at: number, what: string } } = {}
		local connections: { RBXScriptConnection } = {}
		local function note(what: string)
			table.insert(stamps, { at = os.clock(), what = what })
		end
		for _, name in { "PreAnimation", "PreSimulation", "PostSimulation", "Heartbeat" } do
			table.insert(
				connections,
				(RunService :: any)[name]:Connect(function()
					note(name)
				end)
			)
		end
		if RunService:IsClient() then
			table.insert(
				connections,
				RunService.PreRender:Connect(function()
					note("PreRender")
				end)
			)
		end
		local within: { [string]: number } = {}
		local latest, frame = {}, {}
		for _ = 1, 5 do
			round += 1
			local now = round
			local ended = 0
			inBeat(function()
				hands[1]:SendMessage("spin", now, steps * 8)
				-- Ordinary code that goes on in the same Heartbeat. Does the Actor begin before it ends?
				Work.run(steps)
				ended = os.clock()
			end)
			wait(function()
				return spun[now] ~= nil
			end)
			task.wait()
			task.wait()
			local span = (spun[now] or {})[1]
			if span ~= nil then
				table.insert(latest, (span.began - ended) * 1000)
				local before, after = -math.huge, math.huge
				for _, stamp in stamps do
					if stamp.at > span.began and stamp.at < span.ended then
						within[stamp.what] = (within[stamp.what] or 0) + 1
					end
					if stamp.at <= span.began then
						before = math.max(before, stamp.at)
					elseif stamp.at >= span.ended then
						after = math.min(after, stamp.at)
					end
				end
				table.insert(frame, (after - span.ended) * 1000)
			end
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		local names = {}
		for name, count in within do
			table.insert(names, `{name} {count}`)
		end
		table.sort(names)
		say(
			"- ordinary events that came while it worked, five times: %s",
			if #names == 0 then "none, so the frame waits for it" else table.concat(names, ", ")
		)
		say("- it begins %.2f ms after the end of the code that sent the message (below 0: beside it)", middle(latest))
		say("- the next ordinary event comes %.2f ms after it has ended", middle(frame))
	end
	-- And the probe's own code, out of turn: what the game's server would be in an Actor.
	do
		local beside, waited, back = {}, {}, {}
		for _ = 1, ROUNDS do
			round += 1
			local now = round
			local sent, mine, mineEnded, turn = 0, 0, 0, 0
			local done = false
			RunService.Heartbeat:Once(function()
				for id = 1, 2 do
					hands[id]:SendMessage("spin", now, steps * 2)
				end
				sent = os.clock()
				task.desynchronize()
				mine = os.clock()
				Work.run(steps * 2)
				mineEnded = os.clock()
				task.synchronize()
				turn = os.clock()
				done = true
			end)
			wait(function()
				return done and spun[now] ~= nil and #spun[now] == 2
			end)
			local shared = 0
			local spans: { Span } = spun[now] or {}
			for _, span in spans do
				shared += math.max(0, math.min(span.ended, mineEnded) - math.max(span.began, mine)) * 500
			end
			table.insert(beside, shared)
			table.insert(waited, (mine - sent) * 1000)
			table.insert(back, (turn - mineEnded) * 1000)
		end
		say(
			"- code of this Actor, out of turn for some %.0f ms, had two others at work beside it for %.1f ms of them",
			PIECE * 2,
			middle(beside)
		)
		say(
			"- task.desynchronize took %.2f ms to go on, and task.synchronize after it %.2f",
			middle(waited),
			middle(back)
		)
	end

	do
		say("\ntrips: a small message from a Heartbeat to an Actor and back, again and again")
		round += 1
		local first = round
		round += 40
		local at: { number } = {}
		local sent = 0
		onEcho = function(of: number)
			if of >= first and of < first + 40 then
				table.insert(at, os.clock())
				if of < first + 39 then
					hands[1]:SendMessage("echo", of + 1, nil, false)
				end
			end
		end
		inBeat(function()
			sent = os.clock()
			hands[1]:SendMessage("echo", first, nil, false)
		end)
		wait(function()
			return #at >= 40
		end)
		onEcho = nil
		local inFirst = 0
		for _, stamp in at do
			if beatsBetween(sent, stamp) == 0 then
				inFirst += 1
			end
		end
		say(
			"- %d of %d came back before the next Heartbeat, the first after %.2f ms. All of them took %.1f ms and %d Heartbeats",
			inFirst,
			#at,
			if at[1] ~= nil then (at[1] - sent) * 1000 else -1,
			if #at > 0 then (at[#at] - sent) * 1000 else -1,
			if #at > 0 then beatsBetween(sent, at[#at]) else -1
		)
	end

	say("\nmessage: ms, the middle one of %d (and the longest)", ROUNDS)
	say(
		"| KB | to send it | until the Actor has it | the Actor sends it back | until it is here | Heartbeats between |"
	)
	say("|---|---|---|---|---|---|")
	for _, size in { 0, 1, 100, 1000, 4000 } do
		local send, there, answer, home, count = {}, {}, {}, {}, {}
		local what: any = if size == 0 then nil else buffer.create(size * 1024)
		if what ~= nil then
			for i = 0, buffer.len(what) - 4, 4 do
				buffer.writeu32(what, i, i * 2654435761 % 4294967296)
			end
		end
		for _ = 1, ROUNDS do
			round += 1
			local now = round
			local before, after = 0, 0
			inBeat(function()
				before = os.clock()
				hands[1]:SendMessage("echo", now, what, true)
				after = os.clock()
			end)
			wait(function()
				return echoed[now] ~= nil and took[now] ~= nil
			end)
			local answered = echoed[now]
			if answered ~= nil and took[now] ~= nil and answered.bytes == size * 1024 then
				table.insert(send, (after - before) * 1000)
				table.insert(there, (answered.got - after) * 1000)
				table.insert(answer, took[now])
				table.insert(home, (answered.back - answered.got) * 1000 - took[now])
				table.insert(count, beatsBetween(before, answered.back))
			end
			task.wait()
		end
		say(
			"| %d | %.3f (%.3f) | %.2f (%.2f) | %.3f (%.3f) | %.2f (%.2f) | %d (%d) |",
			size,
			middle(send),
			most(send),
			middle(there),
			most(there),
			middle(answer),
			most(answer),
			middle(home),
			most(home),
			middle(count),
			most(count)
		)
	end

	say("\nother:")
	for _, kind in { "buffer", "string" } do
		local make, read = {}, {}
		local ok, why = pcall(function()
			local what: any = buffer.create(1000 * 1024)
			if kind == "string" then
				what = buffer.tostring(what)
			end
			for _ = 1, ROUNDS do
				round += 1
				local now = round
				local start = os.clock()
				local shared = (SharedTable :: any).new()
				shared.what = what
				table.insert(make, (os.clock() - start) * 1000)
				hands[1]:SendMessage("shared", now, shared)
				wait(function()
					return took[now] ~= nil
				end)
				table.insert(read, took[now] or -1)
			end
		end)
		if ok then
			say(
				"- 1000 KB in a SharedTable as a %s: %.3f ms to put it in, %.3f to read it",
				kind,
				middle(make),
				middle(read)
			)
		else
			say("- a SharedTable takes no %s: %s", kind, tostring(why))
		end
	end
	do
		local turn, home = {}, {}
		local fired = folder:WaitForChild("Fired") :: BindableEvent
		local heard = 0
		local connection = fired.Event:Connect(function(got: number, turned: number, _: any)
			local now = os.clock()
			table.insert(turn, (turned - got) * 1000)
			table.insert(home, (now - turned) * 1000)
			heard += 1
		end)
		local what = buffer.create(1000 * 1024)
		for n = 1, ROUNDS do
			hands[1]:SendMessage("fire", what)
			wait(function()
				return heard >= n
			end)
		end
		connection:Disconnect()
		say(
			"- 1000 KB back by a BindableEvent, %d of %d: %.2f ms until the Actor has its turn, %.2f until it is here",
			heard,
			ROUNDS,
			middle(turn),
			middle(home)
		)
	end
	round += 1
	hands[1]:SendMessage("require", round)
	wait(function()
		return required[round] ~= nil
	end)
	local answer = required[round] or { "no answer", "no answer" }
	say("- require out of turn, of a module that is loaded: %s. Of one that isn't: %s", answer[1], answer[2])

	for _, hand in hands do
		hand:Destroy()
	end
	say("\n%s: done, %.0f s", where, os.clock() - began)
	print(table.concat(lines, "\n"))
	folder:SetAttribute(`{where}Done`, true)
end
