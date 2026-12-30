--!strict
-- Rodustry: original file (GPL-3.0).
-- The benchmark of the states a player is in, in Roblox: it plays them on a client that runs, round after round along the same way, and
-- times each frame. It needs nothing of the client: it stands beside it, and takes the frame's step over (Core.app).
-- docs/lanes/states.md says how to run it, and what each number means.
--
--   local run = States.start(options)     begins with the client's next frame. The client has to be there, but needn't have loaded
--   run.done                              true once it is over, and then
--   run.result                            Results.Result
--
-- Between two states a fixed piece of work is done (options.pulse), one a frame, in frames that aren't timed. How long it takes says how
-- fast the computer was just then.
--
-- The rounds before all others, 0, is the first time that the game shows any of it: that is in `first`, and in no middle.
--
-- 60 frames a second hide what a frame costs below 16.7 ms. So there are rounds after the others in which nothing is done but to burn a fixed time in
-- each frame, on top of it: the frame's length less that is what it costs, Roblox's part too. A client takes itself for slow then, as it is, so it
-- has rounds of its own, and is in no other number.
--
-- With a flag, the rounds take turns: as it is, a, and with the flag's value, b, in the order a b b a, so that a computer that becomes slower
-- does so for both. A flag is a text, "core/graphics/FloorRenderer.jumps=false": a module under Rodustry, or "client/Pace.BUDGET=0.008" for one of the
-- client's own, a field of it, and true, false, nil or a number. It has to be a field that the game reads as it goes.
--# selene: allow(undefined_variable)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stats = game:GetService("Stats")

local Results = require("./Results")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core: any, OwnedCampaign: any, Vars: any

local States = {}

-- The game's modules, which the state "empty" is without. Returns Core.
function States.core(): any
	if Core == nil then
		Core = require(core:WaitForChild("arc"):WaitForChild("Core"))
		OwnedCampaign = require(core:WaitForChild("net"):WaitForChild("OwnedCampaign"))
		Vars = require(core:WaitForChild("Vars"))
	end
	return Core
end

-- What the groups have, in the order they are played.
States.GROUPS = { "menu", "entering", "small", "flying", "planets", "research", "base", "fight", "sector" }
States.ROUNDS, States.SECONDS = 5, 4
-- The rounds that say what a frame costs, how long each burns, in seconds, and how long in each frame, in ms.
States.COSTS, States.BURNS, States.BURN = 4, 3, 20
-- How long opening and closing a dialog is timed, in seconds, with all that comes after it.
States.OPENS = 1
-- How long nothing is timed after the world came, and after the camera or a dialog moved, in seconds.
States.ARRIVES, States.RESTS = 4, 0.75
-- How many frames have a pulse, between two states.
States.PULSES = 8
-- How far the camera flies, in tiles a second, and how much of the world's half its way goes around the middle.
States.SPEED, States.AROUND = 24, 0.5
-- And over a base how far from its core, in tiles.
States.BASE = 15
-- How long the world may take to come, or to be left, in seconds.
States.PATIENCE = 90
-- How long the game may take to load, in seconds.
States.LOADS = 600

export type Options = {
	pulse: () -> number,
	groups: { string }?,
	rounds: number?,
	seconds: number?,
	flag: string?,
	-- What the result says of itself: which build it was.
	about: { [string]: any }?,
	-- Hears what is played now.
	say: ((text: string) -> ())?,
	-- os.clock, unless a test has its own.
	clock: (() -> number)?,
	-- How many rounds say what a frame costs, 0 for none, and how many ms are burned in each frame.
	costs: number?,
	burn: number?,
	-- Lets so much time go by with work, in seconds, unless a test has its own.
	burns: ((seconds: number) -> ())?,
	-- Has the server set a scene, Scenes' "base", "fight", "clear" or "sector": returns once it stands. The states that need one can't be
	-- played without it.
	scene: ((name: string) -> ())?,
}
export type Run = { done: boolean, result: Results.Result, stop: () -> () }

type Flag = { module: any, field: string, before: any, after: any }

function States.flag(text: string): Flag
	local path, field, value = string.match(text, "^([%w_/]+)%.([%w_]+)=([%w%.%-]+)$")
	if path == nil then
		error(`a flag is "core/graphics/FloorRenderer.jumps=false", not "{text}"`, 0)
	end
	local at: any
	local names = string.split(path :: string, "/")
	if names[1] == "client" then
		at = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("RodustryClient")
		table.remove(names, 1)
	else
		at = ReplicatedStorage:WaitForChild("Rodustry")
	end
	for _, name in names do
		at = at:WaitForChild(name, 5) or error(`no module for the flag "{text}"`, 0)
	end
	local module = (require :: any)(at)
	local after: any
	if value == "true" or value == "false" then
		after = value == "true"
	elseif value ~= "nil" then
		after = tonumber(value) or error(`the flag's value is true, false, nil or a number, not "{value}"`, 0)
	end
	return { module = module, field = field :: string, before = module[field], after = after }
end

local function stat(name: string): number
	local ok, value = pcall(function(): any
		return (Stats :: any)[name]
	end)
	return if ok and type(value) == "number" then value else 0
end

local function burner(clock: () -> number): (seconds: number) -> ()
	return function(seconds: number)
		local till = clock() + seconds
		repeat
			local now = clock()
		until now >= till
	end
end

-- What frames cost that each had so much burned in them: the middle one's length without that, in ms.
function States.cost(frames: { number }, burned: { number }): number
	local own = table.create(#frames)
	for i, ms in frames do
		own[i] = ms - burned[i]
	end
	return (Results.spread(own))
end

local function none(): { cpu: number, gpu: number, draws: number, guis: number, instances: number }
	return { cpu = 0, gpu = 0, draws = 0, guis = 0, instances = 0 }
end
local function add(sums: { cpu: number, gpu: number, draws: number, guis: number, instances: number })
	-- Roblox has these in seconds.
	sums.cpu += stat("RenderCPUFrameTime") * 1000
	sums.gpu += stat("RenderGPUFrameTime") * 1000
	sums.draws += stat("SceneDrawcallCount")
	sums.guis += stat("UI2DDrawcallCount")
	sums.instances += stat("InstanceCount")
end

-- The same place before the game's client runs: what Roblox and Studio cost by themselves. It has as many rounds as another state. `wait` lets a frame of
-- Roblox's go by. Goes into the result as its first row.
function States.empty(options: Options, wait: () -> ()): Results.Row
	local clock = options.clock or os.clock
	local burns = options.burns or burner(clock)
	local row: Results.Row = { state = "empty", variant = "a", first = nil, rounds = {}, costs = {}, slow = {} }
	local say: (text: string) -> () = options.say or function(_text) end
	-- So many seconds of frames, with so much burned in each: how long they were, and how long of that burned.
	local function frames(seconds: number, burn: number, each: (() -> ())?): ({ number }, { number })
		local lengths, burned = {}, {}
		wait()
		local start = clock()
		local from = start
		repeat
			local before = clock()
			if burn > 0 then
				burns(burn / 1000)
			end
			table.insert(burned, (clock() - before) * 1000)
			wait()
			local now = clock()
			table.insert(lengths, (now - from) * 1000)
			from = now
			if each ~= nil then
				each()
			end
		until from - start >= seconds
		return lengths, burned
	end
	local function beat(): { number }
		local out = {}
		for i = 1, States.PULSES do
			out[i] = options.pulse()
			wait()
		end
		return out
	end
	say("empty")
	frames(States.ARRIVES, 0)
	for i = 0, options.rounds or States.ROUNDS do
		local pulses, sums = beat(), none()
		local lengths = frames(options.seconds or States.SECONDS, 0, function()
			add(sums)
		end)
		table.move(beat(), 1, States.PULSES, #pulses + 1, pulses)
		local numbers = Results.round(lengths, table.create(#lengths, 0), sums, pulses)
		if i == 0 then
			row.first = numbers
		else
			table.insert(row.rounds, numbers)
		end
	end
	for _ = 1, options.costs or States.COSTS do
		local pulse = Results.spread(beat())
		table.insert(row.costs :: any, { States.cost(frames(States.BURNS, options.burn or States.BURN)), pulse })
	end
	return row
end

function States.start(options: Options): Run
	local clock = options.clock or os.clock
	local rounds, seconds = options.rounds or States.ROUNDS, options.seconds or States.SECONDS
	local say: (text: string) -> () = options.say or function(_text) end
	local groups: { string } = options.groups or States.GROUPS
	for _, name: string in groups do
		if table.find(States.GROUPS, name) == nil then
			error(`no state "{name}": there are {table.concat(States.GROUPS, ", ")}`, 0)
		end
	end
	local flag = if options.flag ~= nil then States.flag(options.flag) else nil
	local app = States.core().app
	local result: Results.Result = { about = table.clone(options.about or {}), rows = {}, failed = {} }
	local run: Run = { done = false, result = result, stop = nil :: any }

	-- What the frames came to that are timed now. began: when the one that is under way did.
	local recording = false
	local frames: { number }, scripts: { number } = {}, {}
	local sums = none()
	-- What is burned in each frame now, in seconds, and what was in those that are timed. costing: these rounds are for that.
	local burns = options.burns or burner(clock)
	local burning, costing = 0, false
	local burned: { number } = {}
	local lastBurned = 0
	local began, script = 0, 0
	local now = clock()

	-- One of the game's frames can be under way for several of the screen's (roblox/client/Pace), and nothing is to change within one. So what
	-- isn't the mouse's is done as one ends.
	local function act(what: () -> ())
		app:post(what)
	end

	-- The thread that plays: each frame of the screen goes on with it once.
	local function frame()
		coroutine.yield()
	end
	local function pass(time: number)
		local till = now + time
		repeat
			frame()
		until now >= till
	end
	local function await(what: string, is: () -> boolean, patience: number?)
		local till = now + (patience or States.PATIENCE)
		while not is() do
			if now > till then
				error(`waited {patience or States.PATIENCE} s for {what}`, 0)
			end
			frame()
		end
	end

	local variant, round = "a", 0
	local pulses: { number } = {}
	local function beat(): { number }
		local out = {}
		for i = 1, States.PULSES do
			out[i] = options.pulse()
			frame()
		end
		-- The frame of the last one is over.
		frame()
		return out
	end
	local function rowOf(state: string): Results.Row
		for _, row in result.rows do
			if row.state == state and row.variant == variant then
				return row
			end
		end
		local row: Results.Row = { state = state, variant = variant, first = nil, rounds = {}, costs = {}, slow = {} }
		table.insert(result.rows, row)
		return row
	end
	local function record(length: number, each: ((at: number) -> ())?, till: (() -> boolean)?): number
		table.clear(frames)
		table.clear(scripts)
		table.clear(burned)
		sums = none()
		recording = true
		local start = now
		local from = start
		repeat
			if each ~= nil then
				each(now - start)
			end
			frame()
			if till ~= nil then
				from = now
				if till() then
					till = nil
				elseif now - start > States.PATIENCE then
					recording = false
					error(`waited {States.PATIENCE} s`, 0)
				end
			end
		until till == nil and now - from >= length
		recording = false
		return start
	end
	-- What was recorded is a round of a state.
	local function keep(state: string)
		local both = table.clone(pulses)
		pulses = beat()
		table.move(pulses, 1, #pulses, #both + 1, both)
		local row, numbers = rowOf(state), Results.round(frames, scripts, sums, both)
		Results.late(row.slow :: any, round, frames, scripts)
		if round == 0 then
			row.first = numbers
		else
			table.insert(row.rounds, numbers)
		end
	end
	-- Times what goes on for so long. each hears how many seconds it is since the start, in each frame, the first one too.
	local function time(state: string, length: number, each: ((at: number) -> ())?)
		if not costing then
			record(length, each)
			keep(state)
			return
		end
		burning = (options.burn or States.BURN) / 1000
		-- One without, so that the first has it from its beginning.
		frame()
		record(States.BURNS, each)
		burning = 0
		local cost = States.cost(frames, burned)
		pulses = beat()
		table.insert(rowOf(state).costs :: any, { cost, (Results.spread(pulses)) })
	end
	-- What happens once, and so many seconds after it is over, if its end can be told. No frame of it is like the next, so it has no cost.
	local function passes(state: string, length: number, each: (at: number) -> (), till: (() -> boolean)?)
		record(length, each, till)
		if not costing then
			keep(state)
		end
	end
	local function once(what: () -> ()): (at: number) -> ()
		local did = false
		return function(_at: number)
			if not did then
				did = true
				act(what)
			end
		end
	end

	-- What a player does with the mouse, by the way that Roblox's own events take.
	local function point(x: number, y: number)
		Core.input:push(function()
			Core.input:mouseAt(math.floor(x), math.floor(y))
		end)
	end
	local function button(down: boolean)
		local input = Core.input
		input:press(function()
			if down then
				input:buttonBegan("MouseButton1", input.x, input.y)
			else
				input:buttonEnded("MouseButton1")
			end
		end)
	end
	local function wheel(turns: number)
		Core.input:press(function()
			Core.input.inputMultiplexer:scrolled(0, turns)
		end)
	end
	local function middle(): (number, number)
		return Core.graphics:getWidth() / 2, Core.graphics:getHeight() / 2
	end

	-- Whatever is open over the game: what a notice says, or a dialog of the state before that failed.
	local function clear()
		local till = now + 10
		while Core.scene:getDialog() ~= nil and now < till do
			act(function()
				local open = Core.scene:getDialog()
				if open ~= nil then
					open:hide()
				end
			end)
			pass(0.3)
		end
	end
	local function loads(): boolean
		return Vars.ui.loadfrag:shown()
	end
	local function look(x: number, y: number)
		act(function()
			Vars.control.input.panning = true
			Core.settings:put("detach-camera", true)
			Core.camera.position:set(x * Vars.tilesize, y * Vars.tilesize)
			Vars.renderer:setScale(4)
			Vars.renderer.camerascale = Vars.renderer.targetscale
		end)
	end
	local function home(): (number, number)
		local own = Vars.player.team:core()
		if own ~= nil then
			return own.tile.x, own.tile.y
		end
		return Vars.world:width() / 2, Vars.world:height() / 2
	end
	local function join()
		Vars.ui.join:connect("roblox", Vars.port)
	end
	local function stands(): boolean
		return Vars.state:isGame() and not loads() and not Vars.renderer:isCutscene()
	end
	local function enter()
		if not Vars.state:isGame() or loads() then
			if Vars.state:isMenu() then
				act(join)
			end
			await("the world", stands)
			pass(States.ARRIVES)
		end
		clear()
		look(home())
		point(3, Core.graphics:getHeight() / 2)
		pass(States.RESTS)
		pulses = beat()
	end

	local function leave()
		clear()
		if not Vars.state:isMenu() then
			act(function()
				Vars.ui.paused:runExitSave()
			end)
			await("the menu", function(): boolean
				return Vars.state:isMenu() and not loads()
			end)
			pass(States.ARRIVES)
		end
		clear()
		point(3, 3)
		pass(States.RESTS)
		pulses = beat()
	end
	-- Has the server set a scene, and waits until the client has all of it.
	local function set(name: string)
		local ask = options.scene or error("the server sets no scenes here", 0)
		local done, why = false, nil :: any
		-- It waits for the server, which this thread can't: the frames go on with it.
		task.spawn(function()
			local ok, thrown: any = pcall(ask, name)
			done, why = true, if ok then nil else thrown
		end)
		await(`the server's "{name}"`, function(): boolean
			return done
		end)
		if why ~= nil then
			error(`the server's "{name}": {why}`, 0)
		end
		pass(States.ARRIVES)
	end
	-- States over what the server has put there, and without it again whatever comes of them.
	local function over(name: string, states: () -> ())
		enter()
		set(name)
		look(home())
		pass(States.RESTS)
		pulses = beat()
		local ok, why: any = pcall(states)
		set("clear")
		if not ok then
			error(why, 0)
		end
	end
	-- A flight in a circle, in tiles.
	local function around(x: number, y: number, reach: number): (at: number) -> ()
		return function(at: number)
			local turn = at * States.SPEED / reach
			look(x + reach * math.sin(turn), y + reach * math.cos(turn))
		end
	end
	-- To another sector, as from the map of the planets.
	local function go(name: string): () -> ()
		return function()
			local preset = Vars.content:sector(name) or error(`no sector "{name}"`, 0)
			local asks = OwnedCampaign.ask or error("only a campaign's owner goes to another sector", 0)
			asks({ type = "playSector", sector = preset.sector })
		end
	end
	local function on(name: string): () -> boolean
		return function(): boolean
			local sector = Vars.state.rules.sector
			return stands() and sector ~= nil and sector.preset ~= nil and sector.preset.name == name
		end
	end

	-- What a dialog has to say, for whoever reads why something couldn't be played.
	local function reads(element: any): string
		local out = ""
		if element ~= nil and element.getText ~= nil then
			out = tostring(element:getText()) .. " "
		end
		if element ~= nil and element.getChildren ~= nil then
			for _, child in element:getChildren() do
				out ..= reads(child)
			end
		end
		return string.sub(out, 1, 200)
	end

	-- A dialog that is opened, stands, is dragged and zoomed, and closed.
	local function dialog(name: string, drags: string, it: any)
		enter()
		passes(
			`{name} opens`,
			States.OPENS,
			once(function()
				it:show()
			end)
		)
		if Core.scene:getDialog() ~= it then
			error(`{name} didn't open. {reads(Core.scene:getDialog())}`, 0)
		end
		pass(States.RESTS)
		time(`{name} stands`, seconds)
		local x, y = middle()
		point(x, y)
		frame()
		button(true)
		-- There and back twice, and a little up and down.
		local wide, high = Core.graphics:getWidth() * 0.2, Core.graphics:getHeight() * 0.1
		time(`{name} {drags}`, seconds, function(at: number)
			local turn = at / seconds * 4 * math.pi
			point(x + wide * math.sin(turn), y + high * math.sin(turn * 2))
		end)
		button(false)
		point(x, y)
		pass(States.RESTS)
		-- Six turns of the wheel out and six in.
		local turns = 0
		local function turn()
			wheel(if turns % 12 < 6 then 1 else -1)
			turns += 1
		end
		time(`{name} zoomed`, seconds, function(at: number)
			local wants = math.floor(at / seconds * 12)
			while turns <= wants do
				turn()
			end
		end)
		while turns % 12 ~= 0 do
			turn()
		end
		pass(States.RESTS)
		passes(
			`{name} closes`,
			States.OPENS,
			once(function()
				it:hide()
			end)
		)
	end

	-- Where research stood before anyone moved it.
	local opening: any = nil
	local plays: { [string]: () -> () } = {
		menu = function()
			leave()
			time("menu", seconds)
		end,
		entering = function()
			if costing then
				return
			end
			leave()
			passes("a world entered", States.ARRIVES, once(join), stands)
		end,
		small = function()
			enter()
			time("small world", seconds)
		end,
		flying = function()
			enter()
			local wide, high = Vars.world:width() / 2, Vars.world:height() / 2
			local fly = around(wide, high, math.min(wide, high) * States.AROUND)
			fly(0)
			pass(States.RESTS)
			time("flying", seconds, fly)
		end,
		base = function()
			over("base", function()
				time("a base of 2,000", seconds)
				local x, y = home()
				local fly = around(x, y, States.BASE)
				fly(0)
				pass(States.RESTS)
				time("flying over a base", seconds, fly)
			end)
		end,
		fight = function()
			over("fight", function()
				time("300 units fight", seconds)
			end)
		end,
		sector = function()
			if costing then
				return
			end
			enter()
			set("sector")
			local from = Vars.state.rules.sector.preset.name
			pulses = beat()
			passes("another sector", States.ARRIVES, once(go("frozenForest")), on("frozenForest"))
			act(go(from))
			await("the first sector", on(from))
			pass(States.ARRIVES)
		end,
		planets = function()
			dialog("planets", "turned", Vars.ui.planet)
		end,
		research = function()
			-- It keeps where it was moved and zoomed to, and each round is to have the same.
			local view = Vars.ui.research.view
			if opening == nil then
				opening = { x = view.panX, y = view.panY, scale = view.scaleX }
			end
			act(function()
				view.panX, view.panY = opening.x, opening.y
				view:setScale(opening.scale)
			end)
			dialog("research", "moved", Vars.ui.research)
		end,
	}

	local function play()
		await("the client", function(): boolean
			return Vars.clientLoaded and Vars.ui ~= nil and not loads()
		end, States.LOADS)
		if not Core.settings:getBool("campaignselect") then
			-- Or the first map of the planets asks which one to begin on.
			Core.settings:put("campaignselect", true)
		end
		local detached = Core.settings:getBool("detach-camera")
		pass(States.ARRIVES)
		local order = if flag ~= nil then { "a", "b", "b", "a" } else { "a" }
		local costs = options.costs or States.COSTS
		local timed = if flag ~= nil then rounds * 2 else rounds
		local count = timed + (if flag ~= nil then costs * 2 else costs)
		for i = 0, count do
			round, costing = i, i > timed
			variant = if i == 0 then "a" else order[(i - 1) % #order + 1]
			if flag ~= nil then
				local value = if variant == "b" then flag.after else flag.before
				act(function()
					flag.module[flag.field] = value
				end)
			end
			for _, name in States.GROUPS do
				if table.find(groups, name) == nil then
					continue
				end
				say(`round {i} of {count}{if flag ~= nil then `, {variant}` else ""}: {name}`)
				local ok, why: any = pcall(plays[name] :: any)
				if not ok then
					recording, burning = false, 0
					Core.input:release()
					table.insert(result.failed, `{name}, round {i}: {why}`)
				end
			end
		end
		clear()
		local ended = false
		act(function()
			Vars.control.input.panning = false
			Core.settings:put("detach-camera", detached)
			ended = true
		end)
		await("the last frame", function(): boolean
			return ended
		end)
	end

	-- What reaches the client over the network in between is its script's work too.
	local provider: any = nil
	local step, own = app.step, rawget(app, "step")
	local receive: any = nil
	local function count(what: any, ...: any): ...any
		local from = clock()
		local function ended(...: any): ...any
			script += (clock() - from) * 1000
			return ...
		end
		return ended(what(...))
	end
	local thread = coroutine.create(play)
	function run.stop()
		if run.done then
			return
		end
		app.step = own
		if provider ~= nil then
			provider.receive = nil
		end
		if flag ~= nil then
			flag.module[flag.field] = flag.before
		end
		run.done = true
	end
	-- A field of each of the two objects, over their classes' methods.
	function app.step(self: any, delta: number, loaded: boolean)
		if provider == nil and Vars.net ~= nil and Vars.net.provider ~= nil then
			provider = Vars.net.provider
			receive = provider.receive
			function provider.receive(other: any, packet: any): any
				return count(receive, other, packet)
			end
		end
		now = clock()
		if recording then
			table.insert(frames, (now - began) * 1000)
			table.insert(scripts, script)
			table.insert(burned, lastBurned)
			add(sums)
		end
		began, script, lastBurned = now, 0, 0
		if burning > 0 then
			burns(burning)
			lastBurned = (clock() - now) * 1000
		end
		local ok, why = count(coroutine.resume, thread)
		if not ok then
			table.insert(result.failed, tostring(why))
		end
		if coroutine.status(thread) == "dead" then
			run.stop()
		end
		count(step, self, delta, loaded)
	end
	return run
end

return States
