--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's two entry scripts, run under Lune (tests/roblox/host.luau): the server has its world, which a player
-- joins, and the client draws its scene through the real draw list, renderer and parts, and the interface over it.

local Api = require("../../src/api")
local assert = require("../assert")
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local keep = require("../keep")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local PacketCodec = require("../../src/net/PacketCodec") :: any
local host = require("./host")
local place = require("./place")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local Core = require("../../src/core/arc/Core") :: any
local Space = require("../../roblox/shared/Space")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

local function signal(): any
	local self: any = {}
	function self.Connect(_self: any, fn: any): any
		self.fire = fn
		return { Disconnect = function() end }
	end
	return self
end

local tests = {
	["a player joins the demo place's world, and its waves come"] = function()
		local it = place.new()
		local world = it.server
		local heartbeat = signal()
		world.services.RunService = { Heartbeat = heartbeat }
		world.services.ServerStorage = roblox.Instance.new("Folder")
		-- A data store that holds what it is given, and a clock that waits for the test.
		local data: { [string]: any } = {}
		world.services.DataStoreService = {
			GetDataStore = function(): any
				return {
					UpdateAsync = function(_store: any, key: string, change: (any) -> any): any
						data[key] = change(data[key]) or data[key]
						return data[key]
					end,
				}
			end,
		}
		local closing: () -> ()
		local threads: { thread } = {}
		world.game.JobId = "this server"
		world.game.BindToClose = function(_self: any, close: () -> ())
			closing = close
		end
		world.task = {
			wait = coroutine.yield,
			spawn = function(run: () -> ())
				local thread = coroutine.create(run)
				table.insert(threads, thread)
				assert.truthy(coroutine.resume(thread))
			end,
		}
		local keeping = host.signal()
		function world.makers.RemoteEvent(): any
			return { OnServerEvent = keeping }
		end
		local ok, err = xpcall(function()
			world.load("roblox/server/init.server")
			assert.equal(#threads, 1)
			-- Players are units, not characters.
			assert.equal(world.services.Players.CharacterAutoLoads, false)
			assert.equal(it.functions.RodustryFiles.OnServerInvoke({}, "locales"), nil)
			assert.truthy(it.functions.RodustryPrinted ~= nil)
			heartbeat.fire(3 / 60)
			assert.equal(Vars.state.updateId, 0)

			local ana = it.machine("ana")
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			assert.equal(PacketCodec.read(ana.packets[1], true).kind.name, "WorldStream")
			heartbeat.fire(3 / 60)
			assert.equal(Vars.state.updateId, 3)
			for _ = 1, 60 do
				heartbeat.fire(1 / 60)
			end
			assert.equal(Vars.state.updateId, 63)
			assert.truthy(#it.loose > 0)
			local player = Groups.player:index(0)
			assert.equal(player.unit.type.name, "alpha")
			assert.equal(player.team:core().items:get(Vars.content:item("copper")), 500)

			-- A text goes through the filter, and what isn't taken is told.
			ana.link:send({ type = "sendChatMessage", message = "/votekick a bad one" })
			assert.equal(#it.asked, 1)
			ana.link:send({ type = "sendChatMessage", message = "hello" })
			assert.equal(ana.events, { { "textRefused", "chat" } })

			-- The files they keep: loaded, changed, and saved in a while and as they leave.
			local KeptFiles = world.load("roblox/shared/KeptFiles")
			local get = it.functions.RodustryKept.OnServerInvoke
			local _, chunks, saving = get(ana.player, 1)
			assert.equal({ chunks, saving }, { 1, true } :: any)
			local function change(name: string, size: number)
				for _, chunk in KeptFiles.packChanges({ { name = name, bytes = buffer.create(size) } }) do
					keeping:fire(ana.player, chunk)
				end
			end
			change("settings.bin", 3)
			change("too large", 2990000)
			change("too much", 2000000)
			assert.equal(ana.events[2], { "notKept", "too much" })
			assert.truthy(coroutine.resume(threads[1]))
			assert.equal(coroutine.status(threads[1]), "suspended")
			local key = `player_{ana.player.UserId}`
			assert.equal(data[key].files, {})
			assert.equal(data[key].holder, "this server")

			-- The first wave comes out of the spawn, and finds a way to the core that isn't through rock.
			assert.equal(Vars.spawner:getSpawns().size, 1)
			Vars.state.wavetime = 1
			local core = player.team:core()
			local nearest = math.huge
			for _ = 1, 60 * 4 do
				for _ = 1, 15 do
					heartbeat.fire(1 / 60)
				end
				for _, unit in Groups.unit do
					if unit.team == Vars.state.rules.waveTeam then
						nearest = math.min(nearest, unit:dst(core))
					end
				end
				if nearest < 40 * 8 then
					break
				end
			end
			assert.truthy(nearest < 40 * 8, tostring(nearest))

			world.services.Players.PlayerRemoving:fire(ana.player)
			assert.equal(data[key].files["settings.bin"], "AAAA")
			assert.equal(data[key].holder, nil)
			closing()
			local tick = Vars.state.updateId
			heartbeat.fire(1 / 60)
			assert.equal(Vars.state.updateId, tick)
			assert.equal(#world.warnings, 0)
		end, debug.traceback)
		local current = Host.current()
		if current ~= nil then
			current:leave()
		end
		if not ok then
			error(err, 0)
		end
	end,

	["the demo's map has what a player needs"] = function()
		local rounds = require("../../roblox/server/Rounds")
		local first, second = rounds(1), rounds(2)
		assert.equal({ first.seed, second.seed }, { 1, 2 })
		local world = Api.createWorld(first)
		local ok, err = xpcall(function()
			local ores: { [string]: number } = {}
			local core = Team.sharded:core().tile
			for _, tile in Vars.world.tiles do
				local ore = if tile:drop() ~= nil and tile:block().name == "air" then tile:drop().name else nil
				-- What is far is no use at the start.
				if ore ~= nil and math.abs(tile.x - core.x) + math.abs(tile.y - core.y) < 60 then
					ores[ore] = (ores[ore] or 0) + 1
				end
			end
			for _, name in { "copper", "lead", "sand", "coal", "scrap", "titanium" } do
				assert.truthy((ores[name] or 0) >= 20, `{name}: {ores[name]}`)
			end
			assert.equal(world:status().teams, { "sharded" })
		end, debug.traceback)
		world:close()
		if not ok then
			error(err, 0)
		end
	end,

	["the client shows its scene and moves only what turns"] = function()
		local player = players.setup()
		local world = player.world
		local rendered = signal()
		local moved = 0
		local hidden = {}
		world.services.StarterGui = {
			SetCoreGuiEnabled = function(_self: any, part: any, on: boolean)
				hidden[part.Name] = not on
			end,
		}
		world.services.Players.LocalPlayer.WaitForChild = function(_self: any, name: string): any
			assert.equal(name, "PlayerGui")
			return player.parent
		end
		world.services.RunService = { RenderStepped = rendered }
		-- A real Folder stands in for the workspace, behind a table that has its camera and BulkMoveTo.
		local folder = roblox.Instance.new("Folder")
		world.workspace.CurrentCamera = { ViewportSize = roblox.Vector2.new(1280, 720) }
		world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
			moved = #parts
			for i, part in parts do
				part.CFrame = frames[i]
			end
		end
		local Backend = world.load("roblox/client/render/PartBackend")
		local new = Backend.new
		Backend.new = function(assets: any, _parent: any): any
			return new(assets, folder)
		end
		world.load("roblox/client/init.client")
		rendered.fire(0)
		local parts = folder:FindFirstChild("Sprites"):GetChildren()
		-- 81 tiles, two squares, an arrow and its shaft, and the two hexagons.
		assert.truthy(#parts > 85, tostring(#parts))
		assert.equal(moved, #parts)
		local floor, top = 0, -math.huge
		for _, part in parts do
			assert.truthy(part.CFrame.Y > 0, "on the screen")
			if math.abs(part.Size.X - 7.5 * Space.STUDS_PER_UNIT) < 1e-3 then
				floor += 1
			end
			top = math.max(top, part.CFrame.Y)
		end
		assert.equal(floor, 81)
		assert.near(world.workspace.CurrentCamera.CFrame.X, 0, 1e-6)
		-- A tick later the two squares have turned. Whatever they touch now may sit at another height.
		rendered.fire(1 / 60)
		assert.truthy(moved >= 2 and moved < 20, tostring(moved))
		assert.equal(#folder:FindFirstChild("Sprites"):GetChildren(), #parts)
		-- Still, nothing moves at all.
		moved = 0
		rendered.fire(0)
		assert.equal(moved, 0)
		-- The interface is over it.
		assert.equal(hidden.PlayerList, true)
		assert.equal(hidden.Chat, nil)
		assert.truthy(#player.parent:FindFirstChild("Rodustry"):GetChildren() > 100)
		assert.equal(#world.warnings, 0)
		Core.scene:resize(1, 1)
		world.workspace.CurrentCamera.ViewportSize = roblox.Vector2.new(1000, 700)
		rendered.fire(1 / 60)
		assert.equal(Core.scene:getWidth(), 1000)
	end,
}

return keep({ Core, Vars, FileSystem }, tests)
