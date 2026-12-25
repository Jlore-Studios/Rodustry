--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/cores: what each of the Actors does that the probe makes. It answers the Actor `Cores` beside it, whose script is Probe's.
-- All that it answers with has the os.clock() of when it began and ended, which is one clock for all Actors of a process.
--# selene: allow(undefined_variable)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:WaitForChild("CoresProbe")
local Work = require(folder:WaitForChild("Work") :: any) :: any

return function(actor: Actor, id: number)
	local main = (actor.Parent :: Instance):WaitForChild("Cores") :: Actor

	actor:BindToMessageParallel("spin", function(round: number, steps: number)
		local began = os.clock()
		Work.run(steps)
		main:SendMessage("spun", round, id, began, os.clock())
	end)

	-- Sends back what it got, or nothing of it. How long sending took goes after it.
	actor:BindToMessageParallel("echo", function(round: number, what: any, back: boolean)
		local got = os.clock()
		main:SendMessage("echoed", round, got, if back then what else nil)
		main:SendMessage("took", round, (os.clock() - got) * 1000)
	end)

	-- The same by an event, which can only be fired once it runs in turn with all others again.
	actor:BindToMessageParallel("fire", function(what: any)
		local got = os.clock()
		task.synchronize()
		local turn = os.clock();
		(folder:WaitForChild("Fired") :: BindableEvent):Fire(got, turn, what)
	end)

	actor:BindToMessageParallel("shared", function(round: number, shared: any)
		local got = os.clock()
		local what = shared.what
		local read = (os.clock() - got) * 1000
		main:SendMessage("echoed", round, got, nil)
		main:SendMessage("took", round, read)
		if type(what) == "nil" then
			warn("cores: nothing in the shared table")
		end
	end)

	-- Whether modules can be required while others run: one that was, and one that wasn't. WaitForChild can't be called then.
	actor:BindToMessageParallel("require", function(round: number)
		local known, knownWhy = pcall(function()
			return require(folder:FindFirstChild("Work") :: any) :: any
		end)
		local new, newWhy = pcall(function()
			return require(folder:FindFirstChild("Unread") :: any) :: any
		end)
		main:SendMessage(
			"required",
			round,
			if known then "works" else tostring(knownWhy),
			if new then "works" else tostring(newWhy)
		)
	end)

	main:SendMessage("ready", id)
end
