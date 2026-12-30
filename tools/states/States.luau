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
-- With a flag, the rounds take turns: as it is, a, and with the flag's value, b, in the order a b b a, so that a computer that becomes slower
-- does so for both. A flag is a text, "core/graphics/FloorRenderer.jumps=false": a module under Rodustry, or "client/Pace.BUDGET=0.008" for one of the
-- client's own, a field of it, and true, false, nil or a number. It has to be a field that the game reads as it goes.
--# selene: allow(undefined_variable)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stats = game:GetService("Stats")

local Results = require("./Results")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local States = {}

-- What the groups have, in the order they are played.
States.GROUPS = { "menu", "small", "flying", "planets", "research" }
States.ROUNDS, States.SECONDS = 5, 4
-- How long opening and closing a dialog is timed, in seconds, with all that comes after it.
States.OPENS = 1
-- How long nothing is timed after the world came, and after the camera or a dialog moved, in seconds.
States.ARRIVES, States.RESTS = 4, 0.75
-- How many frames have a pulse, between two states.
States.PULSES = 8
-- How far the camera flies, in tiles a second, and how much of the world's half its way goes around the middle.
States.SPEED, States.AROUND = 24, 0.5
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
	local app = Core.app
	local result: Results.Result = { about = table.clone(options.about or {}), rows = {}, failed = {} }
	local run: Run = { done = false, result = result, stop = nil :: any }

	-- What the frames came to that are timed now. began: when the one that is under way did.
	local recording = false
	local frames: { number }, scripts: { number } = {}, {}
	local sums = { cpu = 0, gpu = 0, draws = 0, guis = 0, instances = 0 }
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
		local row: Results.Row = { state = state, variant = variant, first = nil, rounds = {} }
		table.insert(result.rows, row)
		return row
	end
	-- Times what goes on for so long. each hears how many seconds it is since the start, in each frame, the first one too.
	local function time(state: string, length: number, each: ((at: number) -> ())?)
		table.clear(frames)
		table.clear(scripts)
		sums = { cpu = 0, gpu = 0, draws = 0, guis = 0, instances = 0 }
		local before = pulses
		recording = true
		local start = now
		repeat
			if each ~= nil then
				each(now - start)
			end
			frame()
		until now - start >= length
		recording = false
		pulses = beat()
		local both = table.clone(before)
		table.move(pulses, 1, #pulses, #both + 1, both)
		local row, numbers = rowOf(state), Results.round(frames, scripts, sums, both)
		if round == 0 then
			row.first = numbers
		else
			table.insert(row.rounds, numbers)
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
	local function enter()
		if not Vars.state:isGame() or loads() then
			if Vars.state:isMenu() then
				act(function()
					Vars.ui.join:connect("roblox", Vars.port)
				end)
			end
			await("the world", function(): boolean
				return Vars.state:isGame() and not loads() and not Vars.renderer:isCutscene()
			end)
			pass(States.ARRIVES)
		end
		clear()
		look(home())
		point(3, Core.graphics:getHeight() / 2)
		pass(States.RESTS)
		pulses = beat()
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
		time(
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
		time(`{name} zoomed`, seconds, function(at: number)
			local wants = math.min(11, math.floor(at / seconds * 12))
			while turns <= wants do
				wheel(if turns < 6 then 1 else -1)
				turns += 1
			end
		end)
		pass(States.RESTS)
		time(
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
			time("menu", seconds)
		end,
		small = function()
			enter()
			time("small world", seconds)
		end,
		flying = function()
			enter()
			local wide, high = Vars.world:width(), Vars.world:height()
			local reach = math.min(wide, high) / 2 * States.AROUND
			local function fly(at: number)
				local turn = at * States.SPEED / reach
				look(wide / 2 + reach * math.sin(turn), high / 2 + reach * math.cos(turn))
			end
			fly(0)
			pass(States.RESTS)
			time("flying", seconds, fly)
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
		local count = if flag ~= nil then rounds * 2 else rounds
		for i = 0, count do
			round = i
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
					recording = false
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
			-- Roblox has these in seconds.
			sums.cpu += stat("RenderCPUFrameTime") * 1000
			sums.gpu += stat("RenderGPUFrameTime") * 1000
			sums.draws += stat("SceneDrawcallCount")
			sums.guis += stat("UI2DDrawcallCount")
			sums.instances += stat("InstanceCount")
		end
		began, script = now, 0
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
