--!strict
-- Rodustry: original file (GPL-3.0).
-- One of the soak's players: the port as a client runs it, on roblox/client's HostNet, but for the screen. It is loaded in a set
-- of modules of its own (bench/loader.luau): each client has its own Vars, Groups and content, as a machine does, and
-- only bytes and plain tables go between it and the server.
local ApplicationListener = require("../../src/core/arc/ApplicationListener") :: any
local Build = require("../../src/core/world/Build") :: any
local Core = require("../../src/core/arc/Core") :: any
local Effect = require("../../src/core/entities/Effect") :: any
local Events = require("../../src/core/arc/Events") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local HeadlessApplication = require("../../src/api/HeadlessApplication")
local host = require("../../tests/roblox/host")
local Log = require("../../src/core/arc/util/Log") :: any
local Logic = require("../../src/core/core/Logic") :: any
local Mathf = require("../../src/core/arc/math/Mathf") :: any
local Net = require("../../src/core/net/Net") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local Player = require("../../src/core/entities/Player") :: any
local Point2 = require("../../src/core/arc/math/geom/Point2") :: any
local Remote = require("../../src/core/gen/Remote") :: any
local Schematics = require("../../src/core/game/Schematics") :: any
local Sprites = require("../../src/view/Sprites") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local Version = require("../../src/core/core/Version") :: any

local client = {}

-- Whatever it is asked, it does nothing.
local function silent(): any
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end

-- Whatever it is asked for, it has another such thing, and that can be called too.
local function void(fields: { [string]: any }): any
	local self: any
	self = setmetatable(fields, {
		__index = function()
			return self
		end,
		__call = function() end,
	})
	return self
end

local function listener(name: string, run: () -> ()): any
	return setmetatable({ [name] = run }, { __index = ApplicationListener })
end

-- link: this player's end of the remotes, as HostNet takes one. sight: what they have for a screen (tools/mirror/sight.luau) and what it is
-- told, or nothing.
function client.new(name: string, seed: number, link: any, sight: any?): any
	local problems: { string } = {}
	local length = 1
	local self: any = { name = name, problems = problems, Vars = Vars, Groups = Groups, loads = 0 }

	Log.logger = function(level: any, text: string)
		-- A snapshot isn't ordered with what was built since it was written, in Java's game either: the next one is right.
		if string.find(text, "Skipping block snapshot", 1, true) ~= nil then
			return
		end
		if level.name == "warn" or level.name == "err" then
			table.insert(problems, `{name}'s log: {text}`)
		end
	end

	local world = host.new()
	world.services.Players = {
		MaxPlayers = 12,
		LocalPlayer = {
			GetNetworkPing = function(): number
				return 0.05
			end,
		},
		GetPlayers = function(): { any }
			return {}
		end,
	}
	local HostNet = world.load("roblox/client/host/HostNet")
	local provider = HostNet.new(link)
	self.provider = provider

	local app
	app = HeadlessApplication.new(listener("init", function()
		Vars.net = Net.new(provider)
		Vars.loadLocales = false
		Vars.headless = false
		Vars.loadSettings()
		Vars.init()
		Vars.initWorld()
		Vars.content:createBaseContent()
		Vars.content:init()
		Core.atlas = Sprites.atlas()
		Vars.content:load()
		-- As the client's launcher has it, so that both ends name the same version.
		Version.init(Version.RODUSTRY)
		-- The scene's root, which HostNet looks through for dialogs, has none.
		Core.scene = {
			root = {
				getChildren = function(): any
					return { size = 0 }
				end,
			},
		}
		Core.camera = { position = Vec2.new(0, 0), width = 700, height = 400 }
		local ui: any = { loadfrag = silent(), join = silent(), chatfrag = silent(), hudfrag = silent() }
		function ui.chatfrag.shown(): boolean
			return false
		end
		-- What a player would be shown as an error.
		for _, shows in { "showErrorMessage", "showException" } do
			ui[shows] = function(_ui: any, ...: any)
				local words = {}
				for i, word in { ... } :: { any } do
					words[i] = if type(word) == "table" and word.message ~= nil
						then tostring(word.message)
						else tostring(word)
				end
				table.insert(problems, `{name} is shown: {table.concat(words, " ")}`)
			end
		end
		Vars.ui = void(ui)
		Vars.renderer = void({ enableEffects = false, animateShields = false, showPings = false })
		Vars.control = {
			sound = silent(),
			input = {
				isBuilding = true,
				getSyncedPlans = function(_input: any, out: any)
					if Vars.player.unit ~= nil and Vars.player:isBuilder() then
						for _, plan in Vars.player.unit.plans do
							if not plan.breaking then
								out:add(plan)
							end
						end
					end
				end,
			},
		}
		NetClient.randomBytes = function(count: number): buffer
			local bytes = buffer.create(count)
			for i = 0, count - 1 do
				buffer.writeu8(bytes, i, (seed * 31 + i * 7) % 256)
			end
			return bytes
		end
		local platform: any = {}
		function platform.getUUID(): string
			return name
		end
		Vars.platform = setmetatable(platform, { __index = silent() })
		Vars.schematics = Schematics.new()
		Vars.player = Player.create()
		Vars.player.name = name
		Vars.player.color:setInt(0xff8000ff)
		-- A mark on the ground is a sprite, and there are none.
		Effect.decal = function() end
		Vars.logic = Logic.new()
		Vars.netClient = NetClient.new()
		Mathf.rand:setSeed(seed)
		if sight ~= nil then
			local given = table.clone(sight.options)
			given.load, given.seed = world.load, seed
			sight.module.begin(given)
		end
	end))
	Core.settings:put("name", name)
	app:init()
	Time.setDeltaProvider(function(): number
		return length
	end)
	-- The buildings that the server has begun and this client hasn't, by their position: Build.beginPlace asks on each side
	-- whether there is room, as Java's, and a unit may stand elsewhere here.
	self.refused = {} :: { [number]: boolean }
	Events.on(EventType.WorldLoadEvent, function()
		self.loads += 1
		table.clear(self.refused)
	end)
	Remote.runs.beginPlace = function(
		unit: any,
		result: any,
		team: any,
		x: number,
		y: number,
		rotation: number,
		...: any
	)
		local room = Build.validPlace(result, team, x, y, rotation)
		self.refused[Point2.pack(x, y)] = if room then nil else true
		local tile = Vars.world:tile(x, y)
		-- A rotateBlock that was lost can have left it here as the server is about to have it.
		local turned = tile ~= nil
			and tile.blockField == result
			and tile.build ~= nil
			and tile.build.rotation == rotation
		-- Its units come a snapshot later than the server's, and so does what they uncover.
		local uncovered = true
		for dx = 0, result.size - 1 do
			for dy = 0, result.size - 1 do
				local from = (result.size - 1) // 2
				uncovered = uncovered and Vars.fogControl:isDiscovered(team, x + dx - from, y + dy - from)
			end
		end
		if
			not room
			and not turned
			and uncovered
			and not Build.validPlaceIgnoreUnits(result, team, x, y, rotation, true, true)
		then
			local there = if tile == nil
				then "nothing"
				else `{tile.blockField.name} of {tile:team().name}, turned {if tile.build ~= nil
					then tile.build.rotation
					else 0}`
			table.insert(
				problems,
				`{name} has no room for a {result.name} that the server has begun, and not for a unit: {x}, {y}, turned {rotation}, on {there}`
			)
		end
		Build.beginPlace(unit, result, team, x, y, rotation, ...)
	end

	function self.enter()
		Vars.netClient:beginConnecting()
		Vars.net:connect(HostNet.ADDRESS, Vars.port, function() end)
	end

	function self.leave()
		Vars.netClient:disconnectQuietly()
		Vars.logic:reset()
	end

	-- Whether they play, and aren't still loading.
	function self.playing(): boolean
		return Vars.net:client() and Vars.state:isGame() and not Vars.netClient.connecting and Vars.player:isAdded()
	end

	-- Whether they are on the server, or on their way in.
	function self.connected(): boolean
		return Vars.net:client()
	end

	function self.receive(data: buffer)
		provider:receive(data)
	end

	-- A frame of so many ticks. act: what the player does in it.
	function self.frame(ticks: number, act: (() -> ())?)
		length = ticks
		local ok, problem = xpcall(function()
			app:frame()
			provider:update()
			if act ~= nil and self.playing() then
				local acted, wrong = xpcall(act :: () -> any, debug.traceback)
				if not acted then
					table.insert(problems, `{name}'s act failed: {wrong}`)
				end
			end
			Vars.asyncCore:begin()
			Vars.logic:update()
			if sight ~= nil then
				sight.module.frame()
			end
			Vars.netClient:update()
			Vars.asyncCore:end_()
		end, debug.traceback)
		if not ok then
			table.insert(problems, `{name}'s frame failed: {problem}`)
		end
	end
	return self
end

return client
