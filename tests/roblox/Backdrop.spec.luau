--!strict
-- Rodustry: original file (GPL-3.0).
-- A world behind a place's own menu (docs/API.md, "A world behind a menu"): the server that shows it to everybody, and the client
-- that shows nothing else.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local DrawList = require("../../src/view/DrawList") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Fx = require("../../src/core/content/Fx") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Horizon = require("../../src/view/Horizon") :: any
local host = require("./host")
local hosted = require("./hosted")
local keep = require("../keep")
local Load = require("../../src/view/Load") :: any
local messaging = require("./messaging")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local rounds = require("../../roblox/server/Rounds")
local serving = require("./serving")
local task = require("@lune/task")
local State = (require("../../src/core/core/GameState") :: any).State
local Vars = require("../../src/core/Vars") :: any
local Views = require("../../roblox/shared/Views")

local CLIENT = "roblox/client"

-- Ana's machine is one of those that only look, and gets a world of a second.
local function serve(): { { serving.Fired } }
	return table.unpack(serving.play(rounds, function(served: serving.Served): any
		served.ana.link:send({ type = "connectConfirm" })
		assert.equal({ served.game:watch(served.ana.player, { everything = true }) }, { true } :: any)
		local fired = { served.tick(), served.tick() }
		served.ana.link:send({ type = "connectConfirm" })
		for i = 3, 60 do
			fired[i] = served.tick()
		end
		return { fired }
	end))
end

-- A client that is a backdrop, to which the server says these views, and to look at the first one. clear: how much of the world
-- comes through what lies over it, from 0 to 1.
local function behind(
	test: (shown: clients.Shown, look: (where: string) -> (), clear: () -> number) -> (),
	views: string?,
	music: string?,
	own: ((player: any) -> ())?
)
	clients.playing(false, function(shown)
		local me = shown.player.world.services.Players.LocalPlayer
		test(shown, function(where: string)
			me:SetAttribute("RodustryLook", where)
		end, function(): number
			return shown.player.parent:FindFirstChild("RodustryBackdrop"):GetChildren()[1].BackgroundTransparency
		end)
	end, function(player)
		player.world.script(CLIENT):SetAttribute("RodustryBackdrop", "14171c")
		player.world.services.Players.LocalPlayer:SetAttribute("RodustryLook", "large")
		player.said = { straight = true, leaves = false, views = views, music = music }
		if own ~= nil then
			own(player)
		end
	end)()
end

local function camera(): { number }
	local at, tilesize = Core.camera.position, Vars.tilesize
	return { at.x / tilesize, at.y / tilesize }
end

return keep({ Core, Vars, FileSystem.current }, {
	["views go over as a text, and one is found by its name or is a place of its own"] = function()
		local views = {
			{ name = "campaign", x = 64, y = 45, width = 74, height = 38 },
			{ name = "hex", x = 64.5, y = 137, width = 80, height = 40 },
		}
		local text = Views.write(views)
		assert.equal(text, "campaign,64,45,74,38;hex,64.5,137,80,40")
		assert.equal(Views.read(text), views)
		assert.equal(Views.find(views, "hex"), views[2])
		assert.equal(Views.find(views, "3,4,50,20"), { name = "3,4,50,20", x = 3, y = 4, width = 50, height = 20 })
		for _, bad in { "", "towers", "1,2,3", "1,2,0,4", "1,2,3,-4", "a,b,c,d", "nan,1,2,3", "1,inf,2,3" } do
			assert.equal(Views.find(views, bad), nil, bad)
		end
		assert.equal(Views.read(""), {})
	end,

	["a server with a backdrop shows its world to everybody, and it goes on though nobody plays"] = function()
		hosted.setup(function(it)
			it.start({
				backdrop = true,
				rounds = hosted.options,
				mayEnter = function(player: any): (boolean, any)
					return player.Name ~= "bo", if player.Name == "bo" then "Not you." else nil
				end,
			})
			assert.equal(it.place.said.straight, true)
			assert.equal(it.place.said.views, "")
			it.beat(10)
			assert.equal(it.server:status().tick, 0)
			it.enter("ana")
			it.enter("bo")
			it.beat(60)
			local all = it.server:players()
			assert.equal(#all, 1)
			assert.equal({ all[1].name, all[1].watcher, all[1].team }, { "ana", true, "derelict" } :: any)
			assert.truthy(it.server:status().tick >= 58, tostring(it.server:status().tick))
			-- One who looks can't be a player.
			local ana = all[1].player
			assert.equal(#it.warnings, 0)
			assert.truthy(ana ~= nil)
		end)
	end,

	["without rounds of the place's own it is Rodustry's show, by a message too"] = function()
		hosted.setup(function(it)
			local self = messaging.begin(it)
			self.ask("start", { backdrop = true, name = "Mine" })
			local status = self.ask("status")
			assert.equal({ status.round.mode, status.round.running }, { "show", true } :: any)
			local views = Views.read(it.place.said.views)
			local names = {}
			for i, view in views do
				names[i] = view.name
			end
			assert.equal(names, { "campaign", "survival", "hex", "towers" })
		end)
	end,

	["battles that no player looks at rest, and one update has two ticks"] = function()
		hosted.setup(function(it)
			it.start({ backdrop = true })
			local idle = function(): any
				return Groups.build.idle
			end
			local function goOn(): { string }
				local out = {}
				local views = it.server.game.world:views()
				for _, view in views do
					for _, place in idle().only or {} do
						local build = Groups.build:index(place - 1)
						if math.abs(build.x / 8 - view.x) < 50 and math.abs(build.y / 8 - view.y) < 30 then
							table.insert(out, view.name)
							break
						end
					end
				end
				return out
			end
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(10)
			assert.equal(idle().only, nil, "nobody has said yet who looks where")
			local tick, updates = it.server:status().tick, Vars.state.updateId
			it.beat(20)
			assert.equal({ it.server:status().tick - tick, Vars.state.updateId - updates }, { 20, 10 })
			-- The first that nobody sees comes into its own beside those that are seen.
			it.server:look(ana.player, "hex")
			it.beat(2)
			assert.equal(goOn(), { "campaign", "hex" })
			it.server:look(bo.player, "towers")
			it.beat(2)
			assert.equal(goOn(), { "campaign", "hex", "towers" })
			it.leave(ana)
			it.beat(2)
			assert.equal(goOn(), { "campaign", "towers" })
			-- The rock in the middle of all four, for a client behind whose pages nothing of them is seen.
			it.server:look(bo.player, "128,92,8,4")
			it.beat(2)
			assert.equal(goOn(), { "campaign" })
			it.server:look(bo.player, "towers")
			it.beat(2)
			assert.equal(goOn(), { "campaign", "towers" })
			-- Another world hears of it as well.
			assert.equal(it.server:nextRound(), true)
			it.beat(4)
			assert.equal(goOn(), { "campaign", "towers" })
			-- Who is left hasn't looked at any yet.
			it.enter("cem")
			it.beat(4)
			it.leave(bo)
			it.beat(2)
			assert.equal(goOn(), { "campaign" })
		end)
	end,

	["a battle rests behind the pages of all who look at it, but for one that is still to be seen"] = function()
		hosted.setup(function(it)
			it.start({ backdrop = true })
			local ana = it.enter("ana").player
			local function look(...: any)
				assert.equal(it.server:look(ana, ...), true)
			end
			local function names(): { string }
				it.beat(2)
				local out = {}
				for i, place in it.server.sees do
					out[i] = place.name
				end
				return out
			end
			look("hex", "none")
			assert.equal(ana:GetAttribute("RodustrySeen"), "none")
			-- Their client makes it ready.
			assert.equal(names(), { "hex" })
			look("hex", "dimmed")
			assert.equal(names(), { "hex" })
			look("hex", "none")
			assert.equal(names(), {})
			look("towers", "none")
			assert.equal(names(), { "towers" })
			look("towers")
			assert.equal(ana:GetAttribute("RodustrySeen"), nil)
			assert.equal(names(), { "towers" })
			look("towers", "none")
			assert.equal(names(), {})
		end)
		hosted.setup(function(it)
			local self = messaging.begin(it)
			self.ask("start", { backdrop = true })
			local ana = self.enter("ana", 7)
			assert.equal(self.ask("look", 7, "towers", "dimmed"), true)
			assert.equal(ana.player:GetAttribute("RodustrySeen"), "dimmed")
			local ok, why = self.try("look", 7, "hex", "some")
			assert.equal(ok, false)
			assert.truthy(string.find(why, '"all", "dimmed" or "none"', 1, true) ~= nil, why)
			assert.equal(ana.player:GetAttribute("RodustryLook"), "towers")
		end)
	end,

	["the place has a client make another battle ready, hears once it is whole, and a look ends it"] = function()
		local function play(it: any, call: (what: string, ...any) -> any, heard: () -> { any }, ana: any)
			local player = ana.player
			local function goesOn(names: { string })
				it.beat(2)
				if it.server == nil then
					-- By messages there is none.
					return
				end
				local out = {}
				for i, place in it.server.sees do
					out[i] = place.name
				end
				table.sort(out)
				assert.equal(out, names)
			end
			local function says(view: any, next: any): number
				local before = #heard()
				ana.link:send({ type = "whole", view = view, next = next })
				it.beat(1)
				return #heard() - before
			end
			assert.equal(call("look", "campaign"), true)
			assert.equal(says("campaign", false), 1)
			assert.equal(heard()[1], { type = "whole", tick = heard()[1].tick, player = "7", view = "campaign" } :: any)
			assert.equal(says("campaign", false), 0, "once")
			goesOn({ "campaign" })
			assert.equal(call("prepare", "hex"), true)
			assert.equal(
				{ player:GetAttribute("RodustryNext"), player:GetAttribute("RodustryLook") },
				{ "hex", "campaign" }
			)
			-- Both go on, and what the client says has to be what it was asked for.
			goesOn({ "campaign", "hex" })
			assert.equal({ says("hex", false), says("towers", true), says(3, true), says(nil, nil) }, { 0, 0, 0, 0 })
			it.beat(60)
			assert.equal({ says("hex", true), says("hex", true) }, { 1, 0 })
			assert.equal(heard()[2].view, "hex")
			-- The next one takes its place.
			assert.equal(call("prepare", "10,20,30,40"), true)
			goesOn({ "10,20,30,40", "campaign" })
			it.beat(60)
			assert.equal(says("hex", true), 0)
			assert.equal(call("prepare", "towers"), true)
			assert.equal(call("prepare", "no such"), false)
			assert.equal(player:GetAttribute("RodustryNext"), "towers")
			assert.equal(call("look", "towers"), true)
			assert.equal(player:GetAttribute("RodustryNext"), nil)
			goesOn({ "towers" })
			it.beat(60)
			assert.equal({ says("towers", true), says("towers", false) }, { 0, 1 })
			-- Behind a page that covers it, the one that may come goes on alone.
			assert.equal(call("look", "towers", "none"), true)
			assert.equal(call("prepare", "hex"), true)
			goesOn({ "hex" })
		end
		hosted.setup(function(it)
			local heard = {}
			it.start({
				backdrop = true,
				onEvent = function(event: any)
					if event.type == "whole" then
						table.insert(heard, event)
					end
				end,
			})
			local ana = it.enter("ana", 7)
			play(it, function(what: string, ...: any): any
				return it.server[what](it.server, ana.player, ...)
			end, function(): { any }
				return heard
			end, ana)
			it.leave(ana)
			it.beat(2)
			assert.equal(it.server.sees, {})
			local bo = it.enter("bo", 8)
			local ok, why = pcall(it.server.prepare, it.server, bo.player, 3)
			assert.equal(ok, false)
			assert.truthy(string.find(why, "prepare takes the view as a text", 1, true) ~= nil, why)
		end)
		hosted.setup(function(it)
			local self = messaging.begin(it)
			self.ask("start", { backdrop = true })
			local ana = self.enter("ana", 7)
			play(it, function(what: string, ...: any): any
				return self.ask(what, 7, ...)
			end, function(): { any }
				local out = {}
				for _, one in self.told do
					if one[1] == "event" and one[2].type == "whole" then
						table.insert(out, one[2])
					end
				end
				return out
			end, ana)
			assert.equal(self.ask("prepare", 999, "hex"), false)
		end)
	end,

	["the place says where a client looks, by a message too"] = function()
		hosted.setup(function(it)
			local self = messaging.begin(it)
			self.ask("start", { backdrop = true })
			local ana = self.enter("ana", 7)
			assert.equal(self.ask("look", 7, "hex"), true)
			assert.equal(ana.player:GetAttribute("RodustryLook"), "hex")
			assert.equal(self.ask("look", 7, "10,20,30,40"), true)
			assert.equal(ana.player:GetAttribute("RodustryLook"), "10,20,30,40")
			assert.equal(self.ask("look", 7, "no such"), false)
			assert.equal(self.ask("look", 999, "hex"), false)
			assert.equal(ana.player:GetAttribute("RodustryLook"), "10,20,30,40")
			local ok, why = self.try("look", 7, 3)
			assert.equal(ok, false)
			assert.truthy(string.find(why, "look takes the view as a text", 1, true) ~= nil, why)
		end)
		hosted.setup(function(it)
			it.start({ rounds = hosted.options })
			local ana = it.enter("ana")
			local ok, why = pcall(it.server.look, it.server, ana.player, "hex")
			assert.equal(ok, false)
			assert.truthy(string.find(why, "the option backdrop", 1, true) ~= nil, why)
		end)
	end,

	["a place that may never need the game has it loaded as it starts it"] = function()
		for _, later in { false, true } do
			hosted.setup(function(it)
				local world, asLate = it.place.server, false
				local server = world.load("roblox/server")
				world.script("roblox/messages/server.server"):SetAttribute("RodustryLater", later)
				local self = messaging.begin(it)
				-- Whoever requires it from now on gets this one.
				world.modules["roblox/server"] = setmetatable({
					start = function(options: any): any
						asLate = true
						return server.start(options)
					end,
				}, { __index = server })
				local ok, why = self.try("status")
				assert.equal({ ok, why }, { false, "Rodustry: the server hasn't been started" } :: any)
				self.ask("start", { backdrop = true })
				assert.equal(asLate, later)
				assert.equal(self.ask("status").round.mode, "show")
			end)
		end
	end,

	["a client loads nothing until there is somewhere to look, and is covered meanwhile"] = function()
		local world = host.new()
		local Backdrop = world.load("roblox/client/Backdrop")
		local player, script_ = host.attributed({}), host.attributed({})
		assert.equal(Backdrop.isOn(script_), false)
		script_:SetAttribute("RodustryBackdrop", "14171c")
		assert.equal(Backdrop.isOn(script_), true)
		local parent = roblox.Instance.new("Folder")
		local sheet = Backdrop.cover(parent, script_)
		assert.equal(sheet:IsDescendantOf(parent), true)
		assert.equal(
			{ string.lower(sheet.BackgroundColor3:ToHex()), sheet.BackgroundTransparency },
			{ "14171c", 0 } :: any
		)
		-- Under whatever the place has, and over the game's own, whose layers are far behind 0.
		assert.equal(sheet.Parent.DisplayOrder, -1)
		local goes = false
		local begun, problem = coroutine.resume(coroutine.create(function()
			Backdrop.awaits(player)
			goes = true
		end))
		assert.equal({ begun, problem }, { true } :: any)
		assert.equal(goes, false)
		player:SetAttribute("RodustryLook", "hex")
		assert.equal(goes, true)
	end,

	["the client shows the world and nothing else, and looks where the place says"] = function()
		local by = serve()
		behind(function(shown, look, clear)
			local player = shown.player
			-- What else is on the screen is the place's.
			assert.equal(shown.hidden, {})
			assert.equal(player.world.services.GuiService.TouchControlsEnabled, true)
			shown.load()
			shown.frame(30)
			local entered = false
			for _, intent in player.sent do
				entered = entered or intent.type == "enter"
			end
			assert.truthy(entered)
			for _, fired in by do
				serving.fire(player, fired)
				shown.frame(1)
			end
			assert.equal(Vars.state:isGame(), true)
			assert.equal(camera(), { 20, 15 })
			-- As many tiles as it takes, both ways.
			assert.near(Core.camera.width / Vars.tilesize, 30 * 2, 0.01)
			-- The ground, the units and what is on the belts come one after another, and nobody sees that.
			assert.equal(clear(), 0)
			shown.frame(90)
			assert.equal(clear(), 1)
			look("small")
			-- What was seen stays where it is until it is covered.
			shown.frame(5)
			assert.truthy(clear() < 1 and clear() > 0, tostring(clear()))
			assert.equal(camera(), { 20, 15 })
			shown.frame(18)
			assert.equal({ camera(), clear() } :: any, { { 30, 20 }, 0 } :: any)
			assert.near(Core.camera.width / Vars.tilesize, 16, 0.01)
			shown.frame(40)
			assert.equal(clear(), 1)
			look("5,6,32,2")
			shown.frame(60)
			assert.equal({ camera(), clear() } :: any, { { 5, 6 }, 1 } :: any)
			-- One that isn't there is the first.
			look("no such")
			shown.frame(60)
			assert.equal({ camera(), clear() } :: any, { { 20, 15 }, 1 } :: any)
			assert.equal(shown.objects(), 0)
			assert.equal(#shown.heard.playing(), 0)
			assert.equal(player.kicked, nil)
		end, "large,20,15,16,33.75;small,30,20,16,9")
	end,

	["the first battle is seen once its floor is there, however long that takes to load, but for a floor that never comes"] = function()
		local by = serve()
		for _, comes in { true, false } do
			-- Who waits for a picture of the floor, and who for the next frame.
			local held: { thread }, waits: { thread } = {}, {}
			local function goOn(all: { thread })
				for _, thread in all do
					task.spawn(thread, 1 / 60)
				end
			end
			local function own(player: any)
				local world, main = player.world, coroutine.running()
				-- What is spawned waits by itself, as in Roblox.
				world.task.spawn = task.spawn
				world.task.wait = function(): number?
					if coroutine.running() == main then
						return 1 / 60
					end
					table.insert(waits, coroutine.running())
					return coroutine.yield()
				end
				for _, name in { "stone1", "stone2", "stone3", "sand-floor1", "sand-floor2", "sand-floor3" } do
					world.replicated.RodustryImages.value ..= `{name} 15 32 32\n`
				end
				local service = pixels.service()
				world.services.AssetService = service
				local read = service.CreateEditableImageAsync
				function service.CreateEditableImageAsync(self: any, content: any): any
					if string.find(tostring(content.Uri), "15", 1, true) ~= nil then
						table.insert(held, coroutine.running())
						coroutine.yield()
					end
					return read(self, content)
				end
			end
			behind(function(shown, _look, clear)
				local player = shown.player
				local Backdrop = player.world.load("roblox/client/Backdrop")
				local FloorBaker = player.world.load("roblox/client/render/FloorBaker")
				local floors, bake = 0, FloorBaker.bake
				FloorBaker.bake = function(...: any): (boolean, boolean)
					local ok, lost = bake(...)
					floors += if ok and not lost then 1 else 0
					return ok, lost
				end
				local function frame(count: number)
					for _ = 1, count do
						local all = waits
						waits = {}
						goOn(all)
						shown.frame(1)
					end
				end
				shown.load()
				frame(30)
				for _, fired in by do
					serving.fire(player, fired)
					frame(1)
				end
				frame(200)
				assert.truthy(#held > 0, "nothing reads a picture")
				assert.equal({ clear(), floors }, { 0, 0 })
				if comes then
					local count = 0
					repeat
						local all = held
						held = {}
						goOn(all)
						frame(1)
						count += 1
					until clear() > 0 or count == 200
					assert.truthy(count < 200 and floors > 0, `{count} frames and {floors} floors`)
				else
					-- It has waited for some of them already.
					Backdrop.PATIENCE = 6
					frame(120)
					assert.equal(clear(), 0)
					frame(240)
				end
				frame(30)
				assert.equal(clear(), 1)
			end, nil, nil, own)
		end
	end,

	["behind a page that covers it nothing is drawn or worked out, and it is back in one frame, as it was"] = function()
		local by = serve()
		behind(function(shown, look, clear)
			local player = shown.player
			local me = player.world.services.Players.LocalPlayer
			local WorldView = player.world.load("roblox/client/render/WorldView")
			local pictures, ticks, view = 0, 0, nil :: any
			local show = WorldView.show
			WorldView.show = function(self: any, ...: any): any
				pictures, view = pictures + 1, self
				return show(self, ...)
			end
			me:SetAttribute("RodustrySeen", "none")
			shown.load()
			local update = Vars.logic.update
			Vars.logic.update = function(self: any)
				ticks += 1
				update(self)
			end
			shown.frame(30)
			for _, fired in by do
				serving.fire(player, fired)
				shown.frame(1)
			end
			assert.equal(Vars.state:isGame(), true)
			-- What is to be seen next is made ready first, unseen.
			assert.truthy(pictures > 0)
			assert.equal(clear(), 0)
			shown.frame(90)
			local moved = 0
			local bulk = player.world.workspace.BulkMoveTo
			player.world.workspace.BulkMoveTo = function(...: any)
				moved += 1
				bulk(...)
			end
			local function counts(frames: number): { any }
				pictures, ticks, moved = 0, 0, 0
				shown.frame(frames)
				return { pictures, ticks, moved, view.backend.seen, clear() }
			end
			Vars.state:set(State.playing)
			local before, tick = player.camera.CFrame, Vars.state.tick
			assert.equal(counts(60), { 0, 0, 0, false, 0 } :: any)
			assert.equal(Vars.state.tick, tick)
			assert.truthy(before.Position.Y < 0, "the camera is turned away")
			-- What a server tells meanwhile leaves nothing behind.
			local core = Core.camera.position
			local bullets = Groups.bullet:size()
			local kind = Vars.content:unit("dagger").weapons:first().bullet
			for _ = 1, 20 do
				kind:create(nil, Vars.state.rules.waveTeam, core.x, core.y, 0)
				Fx.coreBurn:at(core.x, core.y)
				shown.frame(1)
			end
			assert.equal(Groups.bullet:size(), bullets)
			me:SetAttribute("RodustrySeen", "all")
			assert.equal(counts(1), { 1, 1, moved, true, 1 } :: any)
			assert.truthy(player.camera.CFrame.Position.Y > 0)
			assert.near(Vars.state.tick - tick, 1, 0.01, "it goes on from where it stood")
			assert.truthy(counts(60)[2] == 60)
			-- Another view is made ready behind the page too.
			me:SetAttribute("RodustrySeen", "none")
			assert.equal(counts(20)[1], 0)
			look("small")
			shown.frame(90)
			assert.equal(counts(20), { 0, 0, 0, false, 0 } :: any)
			me:SetAttribute("RodustrySeen", nil)
			shown.frame(1)
			assert.equal({ camera(), clear() } :: any, { { 30, 20 }, 1 } :: any)
			WorldView.show = show
		end, "large,20,15,16,33.75;small,30,20,16,9")
	end,

	["another place is made ready in small pieces while the first is seen, and the camera turns to it at once"] = function()
		local by = serve()
		behind(function(shown, look, clear)
			local player = shown.player
			local me = player.world.services.Players.LocalPlayer
			me:SetAttribute("RodustryLook", "first")
			local PartBackend = player.world.load("roblox/client/render/PartBackend")
			-- There are few here.
			player.world.load("roblox/client/Ready").COMES = 8
			player.world.load("roblox/client/Stage").GOES = 8
			local made, gone, moved, covered = 0, 0, 0, false
			-- How many sprites each view has.
			local has: { [any]: number } = {}
			local create, destroy = PartBackend.create, PartBackend.destroy
			PartBackend.create = function(self: any, ...: any): any
				made += 1
				has[self] = (has[self] or 0) + 1
				return create(self, ...)
			end
			PartBackend.destroy = function(self: any, ...: any)
				gone += 1
				has[self] = (has[self] or 0) - 1
				destroy(self, ...)
			end
			local function views(): number
				local count = 0
				for _, sprites in has do
					count += if sprites > 0 then 1 else 0
				end
				return count
			end
			local bulk = player.world.workspace.BulkMoveTo
			player.world.workspace.BulkMoveTo = function(self: any, parts: { any }, frames: any)
				moved += #parts
				bulk(self, parts, frames)
			end
			shown.load()
			shown.frame(30)
			for _, fired in by do
				serving.fire(player, fired)
				shown.frame(1)
			end
			shown.frame(150)
			local floor = Vars.renderer.blocks.floor
			local function chunks(): number
				local count = 0
				for _, column in floor.cache do
					for _, chunk in column do
						count += if #chunk > 0 then 1 else 0
					end
				end
				return count
			end
			-- What the client has said of views since the last call.
			local read = #player.sent
			local function said(): { string }
				local out = {}
				for i = read + 1, #player.sent do
					local intent = player.sent[i]
					if intent.type == "whole" then
						table.insert(out, `{intent.view} {intent.next}`)
					end
				end
				read = #player.sent
				return out
			end
			-- The most that one frame of so many made, of sprites and of the floor's chunks, and how many of both all did.
			local function frames(
				count: number,
				until_: (() -> boolean)?
			): { most: number, all: number, chunks: number, frames: number }
				local most, all, mostChunks = 0, 0, 0
				covered = false
				for n = 1, count do
					local before = chunks()
					made = 0
					shown.frame(1)
					most, all = math.max(most, made), all + made
					mostChunks = math.max(mostChunks, chunks() - before)
					covered = covered or clear() < 1
					if until_ ~= nil and until_() then
						return { most = most, all = all, chunks = mostChunks, frames = n }
					end
				end
				return { most = most, all = all, chunks = mostChunks, frames = count }
			end
			local FIRST, SECOND = { 34, 34 }, { 104, 50 }
			assert.equal({ camera(), clear() } :: any, { FIRST, 1 } :: any)
			local there = chunks()
			me:SetAttribute("RodustryNext", "far")
			local ready = frames(200)
			assert.equal({ camera(), covered } :: any, { FIRST, false } :: any)
			assert.equal(said(), { "far true" })
			assert.truthy(chunks() - there >= 2, "it has a floor of its own")
			assert.truthy(ready.all >= 30, `{ready.all} sprites`)
			assert.truthy(
				ready.most <= 10 and ready.chunks <= 1,
				`{ready.most} sprites and {ready.chunks} chunks in a frame`
			)
			-- One that is ready is looked at within a quarter of a second, and what is new then is what happened meanwhile.
			-- Also by a client whose pictures wait, which has some of what is around the view for a camera that goes on.
			local Slow = player.world.load("roblox/client/Slow")
			local waits = Slow.waits
			Slow.waits = function(): number
				return 4
			end
			me:SetAttribute("RodustryNext", nil)
			look("far")
			local turned = frames(15, function(): boolean
				return camera()[1] == SECOND[1]
			end)
			assert.truthy(turned.frames <= 8, `after {turned.frames} frames`)
			assert.equal(clear(), 0, "the sheet is over it as it turns")
			local after = frames(15 - turned.frames)
			assert.equal(clear(), 1)
			Slow.waits = waits
			assert.equal({ turned.chunks, after.chunks }, { 0, 0 })
			assert.truthy(
				turned.most + after.all <= ready.all / 4,
				`{turned.most} and {after.all} of {ready.all} sprites`
			)
			shown.frame(5)
			assert.equal(said(), { "far false" })
			-- What was left goes in pieces, until only what is seen has sprites.
			assert.equal(views(), 2)
			local most = 0
			for _ = 1, 200 do
				gone = 0
				shown.frame(1)
				most = math.max(most, gone)
			end
			assert.equal(views(), 1)
			assert.truthy(most > 0 and most <= 16, `{most} sprites go in a frame`)
			-- One that isn't ready is made in the same pieces, and what is seen stays until then.
			look("third")
			local late = frames(300, function(): boolean
				return clear() < 1
			end)
			assert.truthy(late.frames > 15 and late.frames < 300, `after {late.frames} frames`)
			assert.equal(camera(), SECOND)
			assert.truthy(late.chunks <= 1, `{late.chunks} chunks in a frame`)
			frames(20)
			assert.equal({ camera(), clear() } :: any, { { 34, 104 }, 1 } :: any)
			assert.equal(said(), { "third false" })
			-- Behind a page that covers all of it too.
			me:SetAttribute("RodustrySeen", "none")
			shown.frame(10)
			moved = 0
			me:SetAttribute("RodustryNext", "first")
			frames(200)
			assert.equal(said(), { "first true" })
			assert.truthy(moved > 0)
			me:SetAttribute("RodustrySeen", nil)
			me:SetAttribute("RodustryNext", nil)
			look("first")
			frames(16)
			assert.equal({ camera(), clear() } :: any, { FIRST, 1 } :: any)
			PartBackend.create, PartBackend.destroy = create, destroy
		end, "first,34,34,30,16.875;far,104,50,30,16.875;third,34,104,30,16.875")
	end,

	["behind a page that dims it, it is drawn four times a second, and the game has a frame in three"] = function()
		local by = serve()
		behind(function(shown, _look, clear)
			local player = shown.player
			local me = player.world.services.Players.LocalPlayer
			local WorldView = player.world.load("roblox/client/render/WorldView")
			local pictures, ticks = 0, 0
			local show = WorldView.show
			WorldView.show = function(self: any, ...: any): any
				pictures += 1
				return show(self, ...)
			end
			shown.load()
			shown.frame(30)
			for _, fired in by do
				serving.fire(player, fired)
				shown.frame(1)
			end
			shown.frame(90)
			local update = Vars.logic.update
			Vars.logic.update = function(self: any)
				ticks += 1
				update(self)
			end
			local moved = 0
			local bulk = player.world.workspace.BulkMoveTo
			player.world.workspace.BulkMoveTo = function(...: any)
				moved += 1
				bulk(...)
			end
			local function counts(frames: number): { number }
				pictures, ticks, moved = 0, 0, 0
				shown.frame(frames)
				return { pictures, ticks }
			end
			assert.equal(counts(60), { 15, 60 })
			me:SetAttribute("RodustrySeen", "dimmed")
			Vars.state:set(State.playing)
			shown.frame(30)
			local tick = Vars.state.tick
			assert.equal(counts(60), { 4, 20 })
			assert.truthy(moved <= 8, `{moved} moves`)
			assert.equal(clear(), 1)
			-- No time is lost.
			assert.near(Vars.state.tick - tick, 60, 3.01)
			me:SetAttribute("RodustrySeen", "all")
			assert.equal(counts(1), { 1, 1 })
			assert.equal(counts(60), { 15, 60 })
			WorldView.show = show
		end)
	end,

	["a world that is only looked at is drawn every four ticks and glides between, and has nothing that is for who plays"] = function()
		local by = serve()
		behind(function(shown, _look, _clear)
			local player = shown.player
			local WorldView = player.world.load("roblox/client/render/WorldView")
			local pictures, corners, glided = 0, 0, 0
			local show, glide = WorldView.show, WorldView.glide
			WorldView.show = function(self: any, list: any, ...: any): any
				pictures += 1
				for i = 0, list.count - 1 do
					local source = if list:kind(i) == DrawList.SPRITE then list:source(i) else nil
					corners += if source ~= nil and source.name == "block-border" then 1 else 0
				end
				return show(self, list, ...)
			end
			WorldView.glide = function(...: any)
				glided += 1
				glide(...)
			end
			shown.load()
			shown.frame(30)
			for _, fired in by do
				serving.fire(player, fired)
				shown.frame(1)
			end
			shown.frame(90)
			pictures, corners, glided = 0, 0, 0
			local others = 0
			for _, build in Groups.build do
				others += if build.team ~= Vars.player.team then 1 else 0
			end
			assert.truthy(others > 0, "there are buildings of somebody else's")
			shown.frame(60)
			assert.equal({ pictures, corners } :: any, { 15, 0 } :: any)
			assert.truthy(glided >= 45, `{glided} frames glided`)
			-- A client in play that is as fast has none of it.
			assert.equal(Load.level, 0.5)
			assert.equal(Horizon.EARSHOT, 0)
			WorldView.show, WorldView.glide = show, glide
		end)
	end,

	["it is silent unless the place says when it has music, and its settings never become the player's"] = function()
		local by = serve()
		for _, music in { "none", "always" } do
			behind(
				function(shown)
					shown.load()
					shown.frame(30)
					for _, fired in by do
						serving.fire(shown.player, fired)
						shown.frame(1)
					end
					assert.equal(Vars.state:isGame(), true)
					shown.frame(12 * 15, 1 / 15)
					local heard = shown.heard.playing()
					assert.equal(#heard, if music == "always" then 1 else 0)
					for _, sound in heard do
						assert.equal({ sound.SoundId ~= "rbxassetid://20", sound.Volume }, { true, 0.5 } :: any)
					end
					-- Longer than it takes until what a player changed is kept (HostApplication.KEEP_SECONDS).
					assert.equal(shown.player.changes, {})
				end,
				nil,
				if music == "always" then music else nil,
				function(player)
					local pack = "music/menu 20 - 70 Anuke, GPL-3.0\n"
					player.lengths = { ["rbxassetid://20"] = 70 }
					for i = 1, 9 do
						pack ..= `music/game{i} {i} - 100 Anuke, GPL-3.0\n`
						player.lengths[`rbxassetid://{i}`] = 100
					end
					player.world.replicated.RodustrySounds = { value = pack }
				end
			)
		end
	end,

	["one that can't go on takes nobody out of the place"] = function()
		local by = serve()
		behind(function(shown, _look, clear)
			shown.load()
			shown.frame(30)
			for _, fired in by do
				serving.fire(shown.player, fired)
				shown.frame(1)
			end
			shown.frame(90)
			assert.equal(clear(), 1)
			shown.fails = true
			local update = Vars.logic.update
			Vars.logic.update = function()
				error("broken")
			end
			shown.frame(400)
			Vars.logic.update = update
			assert.equal(shown.player.kicked, nil)
			assert.equal(clear(), 0)
		end)
	end,
})
