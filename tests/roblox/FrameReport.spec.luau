--!strict
-- Rodustry: original file (GPL-3.0).
-- Frame times from the players' devices (docs/API.md, "How it runs for your players"): the option of the place's server, by its functions and by
-- messages, and the whole client that counts.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local fs = require("@lune/fs")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local host = require("./host")
local hosted = require("./hosted")
local keep = require("../keep")
local luau = require("@lune/luau")
local messaging = require("./messaging")
local Report = require("../../src/api/FrameReport")
local rounds = require("../../roblox/server/Rounds")
local serving = require("./serving")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

local MACHINE = { input = 2, display = 2, screen = 5, quality = 3, memory = 4 }

-- What a client sends of a world that ran at so many ms a frame.
local function report(ms: number): buffer
	local counter = Report.new()
	for _ = 1, 100 do
		counter:frame(counter:slot(Report.WORLD, 0, 0), ms, 1, 0, 0, 0, 0)
	end
	return counter:write(MACHINE) :: buffer
end

-- The server's remote, as a server makes it from here on, by its name.
local function remotes(world: any): { [string]: any }
	local made: { [string]: any } = {}
	local before = world.makers.RemoteEvent
	function world.makers.RemoteEvent(): any
		local remote: any = host.attributed({ OnServerEvent = host.signal() })
		return setmetatable(remote, {
			__newindex = function(self: any, field: string, value: any)
				if field == "Name" then
					made[value] = self
					if value ~= "RodustryFrameReport" then
						-- What the other modules expect of the test.
						self.OnServerEvent = before().OnServerEvent
					end
				end
				rawset(self, field, value)
			end,
		})
	end
	return made
end

export type Counted = {
	shown: clients.Shown,
	-- Frames of this length, by the client's clock too.
	run: (count: number, ms: number) -> (),
	-- The reports that it sent, as its server reads them.
	reports: { any },
	remote: any,
	-- The states of the newest, by name, and with a dialog's after it.
	last: () -> { [string]: any },
}

-- A client whose server wants reports, before its first frame. serves: what the server sends once it asks for the world.
local function counting(test: (it: Counted) -> (), attributes: { [string]: any }?)
	local now = 100
	local it: any = { reports = {} }
	local remote = host.attributed({
		FireServer = function(_self: any, data: buffer)
			local read = Report.read(data, 180)
			assert.truthy(read ~= nil, "the server reads what a client writes")
			table.insert(it.reports, read)
		end,
	})
	remote:SetAttribute("Seconds", 60)
	for name, value in attributes or {} do
		remote:SetAttribute(name, value)
	end
	it.remote = remote
	clients.playing(false, function(shown)
		it.shown = shown
		function it.run(count: number, ms: number)
			for _ = 1, count do
				now += ms / 1000
				shown.frame(1, ms / 1000)
			end
		end
		function it.last(): { [string]: any }
			local by = {}
			for _, one in it.reports[#it.reports].states do
				by[if one.dialog ~= nil then `{one.state} {one.dialog}` else one.state] = one
			end
			return by
		end
		test(it)
	end, function(player)
		player.world.os = setmetatable({
			clock = function(): number
				return now
			end,
		}, { __index = os })
		player.world.replicated.RodustryFrameReport = remote
		player.world.services.Stats = {
			RenderCPUFrameTime = 0.005,
			RenderGPUFrameTime = 0,
			GetTotalMemoryUsageMb = function(): number
				return 1234
			end,
		}
	end)()
end

return keep({ Core, Vars, FileSystem.current }, {
	["a place that wants it hears how the game runs for its players, and nothing that no client says"] = function()
		hosted.setup(function(it)
			local made = remotes(it.place.server)
			local heard = {}
			local options: any = { rounds = hosted.options, frameReport = {} }
			function options.onEvent(event: any)
				if event.type == "frameReport" then
					table.insert(heard, event)
				end
			end
			it.start(options)
			local remote = made.RodustryFrameReport
			assert.equal({ remote:GetAttribute("Seconds"), remote:GetAttribute("Shows") }, { 60, false } :: any)
			local ana = it.enter("ana")
			local function says(what: any)
				remote.OnServerEvent:fire(ana.player, what)
				it.beat(1)
			end
			says(report(20))
			assert.equal(#heard, 1)
			local event = heard[1]
			assert.equal(
				{ event.player, event.input, event.screen, event.quality, event.memory, event.seconds },
				{ tostring(ana.player.UserId), "mouse", 900, 3, 1500, 2 } :: any
			)
			assert.equal(type(event.tick), "number")
			assert.equal({ event.states[1].state, event.states[1].frames }, { "world", 100 } :: any)
			assert.equal({ table.isfrozen(event), table.isfrozen(event.states) }, { true, true })
			-- docs/API.md's own sums take it.
			local page = fs.readFile("docs/API.md")
			local code = string.match(page, "\n```lua\n(local sums = .-)\n```\n") :: string
			local sums, adds = luau.load(`{code}\nreturn sums, onEvent`, { debugName = "docs/API.md" })()
			adds({ type = "joined" })
			adds(event)
			adds(event)
			assert.equal(
				sums,
				{
					["mouse world  0"] = {
						reports = 2,
						seconds = 4,
						frames = 200,
						over33 = 0,
						over100 = 0,
						over500 = 0,
						script = 200,
						slow = 0,
					},
				} :: any
			)
			-- What is none of a client's counts for how often it may, as what is does.
			says("a text")
			says(buffer.create(60000))
			assert.equal(#heard, 1)
			says(report(20))
			assert.equal(#heard, 1, "three at once, and then two a minute")
			it.place.now += 31
			says(report(20))
			says(report(20))
			assert.equal(#heard, 2)
			it.place.now += 3600
			for _ = 1, 10 do
				says(report(20))
			end
			assert.equal(#heard, 5)
			it.place.now += 3600
			it.leave(ana)
			says(report(20))
			assert.equal(#heard, 5)
		end)
	end,

	["the option is there by a message too, and what it can't be is said"] = function()
		hosted.setup(function(it)
			local made = remotes(it.place.server)
			local self = messaging.begin(it)
			local rounds_ = { mode = "survival", maps = "ridges", seed = 3 }
			for _, wrong in
				{
					{ seconds = 59 },
					{ seconds = 0 / 0 },
					{ seconds = math.huge },
					{ seconds = "60" },
					{ shows = 1 },
					{ often = true },
				} :: { any }
			do
				local ok, why = self.try("start", { playlist = rounds_, frameReport = wrong })
				assert.equal(ok, false)
				assert.truthy(string.find(why, "frameReport", 1, true), why)
			end
			assert.equal(made.RodustryFrameReport, nil)
			self.ask("start", { playlist = rounds_, frameReport = { seconds = 120, shows = true } })
			local remote = made.RodustryFrameReport
			assert.equal({ remote:GetAttribute("Seconds"), remote:GetAttribute("Shows") }, { 120, true } :: any)
			remote.OnServerEvent:fire(self.enter("ana").player, report(20))
			it.beat(1)
			local told = nil
			for _, one in self.told do
				told = if one[2].type == "frameReport" then one[2] else told
			end
			assert.equal(told.states[1].frames, 100)
		end)
	end,

	["without the option there is no remote, and a client counts nothing"] = function()
		hosted.setup(function(it)
			local made = remotes(it.place.server)
			it.start({ rounds = hosted.options })
			assert.equal(made.RodustryFrameReport, nil)
		end)
		clients.playing(false, function(shown)
			shown.frame(1)
			assert.equal(rawget(Core.app, "step"), nil)
		end)()
	end,

	["a client counts loading, the menu, a dialog, the change to a world, the world and a fight in it"] = function()
		local by = table.unpack(serving.play(rounds, function(served: serving.Served): any
			served.ana.link:send({ type = "connectConfirm" })
			local fired = { served.take() }
			for i = 1, 30 do
				fired[i + 1] = served.tick()
			end
			return { fired }
		end))
		counting(function(it)
			local shown = it.shown
			repeat
				it.run(1, 110)
			until Vars.clientLoaded
			-- Loading is slow, but that alone sends nothing.
			it.run(100, 20)
			assert.equal(#it.reports, 0)
			Vars.ui.settings:show()
			it.run(100, 50)
			assert.equal(#it.reports, 0)
			Vars.ui.settings:hide()
			it.run(20, 20)
			-- It was slow, and is left: the server is told at once.
			assert.equal(#it.reports, 1)
			local first = it.reports[1]
			assert.equal({ first.input, first.screen, first.quality, first.memory }, { "mouse", 720, nil, 1000 } :: any)
			local states = it.last()
			assert.truthy(states.loading.over100 >= 1)
			assert.near(states["menu settings"].frames, 100, 10)
			assert.near(states["menu settings"].p95, 50, 1)
			assert.equal(states["menu settings"].renderCpu, 5)
			assert.equal({ states.menu.units, states.menu.renderGpu }, {} :: { any })

			-- Once a minute at most, however often it goes to and fro.
			Vars.ui.settings:show()
			it.run(60, 50)
			Vars.ui.settings:hide()
			it.run(20, 20)
			assert.equal(#it.reports, 1)

			Vars.ui.join:connect("roblox", Vars.port)
			it.run(100, 20)
			for i, fired in by do
				serving.fire(shown.player, fired)
				it.run(if i == 1 then 5 else 1, 20)
			end
			assert.equal(Vars.state:isGame(), true)
			it.run(60, 20)
			-- Three of an enemy's on the screen, and one far off.
			local at = Core.camera.position
			for i, x in { 0, 20, -20, 5000 } do
				local unit = Vars.content:unit("dagger"):create(Team.crux)
				unit:set(at.x + x, at.y + 10)
				unit.id = 90000 + i
				unit:add()
			end
			it.run(80, 30)
			-- In a world with all of it a frame makes no garbage.
			local module = shown.player.world.load("roblox/client/FrameReport")
			local self = module.new(it.remote, false, 0)
			local function frames(from: number, till: number)
				for i = from, till do
					self:before(i / 1000)
					self:after(i / 1000, i / 1000 + 0.0001)
				end
			end
			frames(1, 3000)
			local before = gcinfo()
			frames(3001, 23000)
			assert.equal(gcinfo() - before, 0, "KB after 20,000 frames")
			assert.truthy(self.slot.frames > 15000 and self.enemies == 3)
			for _, unit in Groups.unit:copy() do
				if unit.team == Team.crux then
					unit:remove()
				end
			end
			it.run(100, 20)
			-- A minute after the last one, whatever runs.
			assert.equal(#it.reports, 1)
			local sent, waited = #it.reports, 0
			repeat
				it.run(1, 20)
				waited += 1
			until #it.reports > sent or waited > 3000
			states = it.last()
			assert.truthy(states.change.frames >= 95, "the loading screen")
			assert.near(states.fight.frames, 80, 12)
			assert.near(states.fight.middle, 30, 0.7)
			assert.equal({ states.fight.units, states.world.over500 }, { 1, 0 })
			assert.truthy(states.world.buildings >= 1)
			local all = 0
			for _, one in it.reports[2].states do
				all += one.seconds
			end
			assert.near(all, 60, 2)
		end)
	end,

	["a window that isn't in front doesn't count, nor a device that slept"] = function()
		counting(function(it)
			repeat
				it.run(1, 20)
			until Vars.clientLoaded
			local uis = it.shown.player.uis
			it.run(200, 20)
			uis.WindowFocusReleased:fire()
			it.run(50, 600)
			uis.WindowFocused:fire()
			it.run(200, 20)
			it.run(1, 25000)
			it.run(50, 20)
			assert.equal(#it.reports, 1)
			assert.equal({ it.last().menu.over100, it.last().menu.over500 }, { 0, 0 })
			assert.near(it.last().menu.frames, 400, 60)
		end)
	end,

	["the numbers stand on the screen for a developer alone"] = function()
		counting(function(it)
			it.run(30, 50)
			local gui = it.shown.player.parent:FindFirstChild("RodustryFrames")
			assert.equal(gui, nil)
			local me = it.shown.player.world.services.Players.LocalPlayer
			me:SetAttribute("RodustryFrames", true)
			it.run(30, 50)
			gui = it.shown.player.parent:FindFirstChild("RodustryFrames")
			local label = gui:GetChildren()[1]
			assert.truthy(string.find(label.Text, "20.0 fps", 1, true), label.Text)
			assert.equal(label.Active, false)
			me:SetAttribute("RodustryFrames", nil)
			it.run(30, 50)
			assert.equal(it.shown.player.parent:FindFirstChild("RodustryFrames"), nil)
		end)
		counting(function(it)
			it.run(3, 50)
			assert.truthy(it.shown.player.parent:FindFirstChild("RodustryFrames") ~= nil)
		end, { Shows = true })
	end,
})
