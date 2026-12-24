--!strict
-- Rodustry: original file (GPL-3.0).
-- A place with its server and the machines of its players, for the specs of the Roblox layer: one set of remotes, whose
-- two ends are theirs. The clock is the test's.

local Api = require("../../src/api")
local host = require("./host")

local place = {}

-- read: what a packet is, by the reader of this visit to the world, as the client's HostNet has it. nil for a late snapshot.
-- confirm: tells the server which ones that reader got.
export type Machine = {
	player: any,
	world: any,
	link: any,
	packets: { buffer },
	events: { { any } },
	read: (data: buffer) -> any,
	confirm: () -> (),
}

export type Place = {
	server: any,
	now: number,
	clock: () -> number,
	-- What the text filter does with a text, and what it was asked.
	filter: (text: string) -> string,
	asked: { string },
	-- The remote functions the server made, by name.
	functions: { [string]: any },
	-- The remote events, by name, and the bundle of each unreliable event that went out.
	remotes: { [string]: any },
	loose: { buffer },
	-- What the place says of the way in and out (Remotes.Said).
	said: any,
	machine: (name: string, shown: string?, id: number?) -> Machine,
	-- How often the server had the classes settled. They aren't: specs share a process (api/Settle.spec).
	settled: number,
	-- Nothing reaches this player's machine any more.
	gone: (player: any) -> (),
}

local ids = 100

function place.new(): Place
	local server = host.new()
	local machines: { [any]: { [string]: any } } = {}
	local self: any = { server = server, now = 0, asked = {}, functions = {}, remotes = {}, loose = {}, settled = 0 }
	local api: any = table.clone(Api)
	function api.settleClasses()
		self.settled += 1
	end
	server.modules["src/api"] = api
	function self.clock(): number
		return self.now
	end
	function self.filter(text: string): string
		return (string.gsub(text, "bad", "###"))
	end
	for _, name in { "Intents", "Events", "Packets", "Snapshots" } do
		self.remotes[name] = {
			OnServerEvent = host.signal(),
			FireClient = function(_remote: any, player: any, ...: any)
				if name == "Snapshots" then
					local _, bundle = ...
					table.insert(self.loose, bundle)
				end
				if machines[player] ~= nil then
					machines[player][name]:fire(...)
				end
			end,
		}
	end
	-- A value, which every machine has as soon as the server sets it.
	self.remotes.About = host.about()
	server.load("roblox/shared/Remotes").create = function(said: any): any
		self.said = said
		return self.remotes
	end
	function server.makers.RemoteFunction(): any
		return setmetatable({}, {
			__newindex = function(remote: any, field: string, value: any)
				rawset(remote, field, value)
				if field == "Name" then
					self.functions[value] = remote
				end
			end,
		})
	end
	server.services.Players = { CharacterAutoLoads = true, MaxPlayers = 30, PlayerRemoving = host.signal() }
	server.services.Players.PlayerRemoving:Connect(function(player: any)
		player.Parent = nil
	end)
	server.services.TextService = {
		FilterStringAsync = function(_self: any, text: string, author: number, context: any): any
			table.insert(self.asked, `{author} {context.Name}: {text}`)
			local shown = self.filter(text)
			return {
				GetNonChatStringForBroadcastAsync = function(): string
					return shown
				end,
				GetNonChatStringForUserAsync = function(_result: any, reader: number): string
					return `{shown} for {reader}`
				end,
			}
		end,
	}

	-- A player's machine, with their end of the link. What comes over it is kept.
	function self.machine(name: string, shown: string?, id: number?): Machine
		ids += 1
		local player: any = { UserId = id or ids, Name = name, DisplayName = shown or name, LocaleId = "en-us" }
		player.Parent = server.services.Players
		host.attributed(player)
		local world = host.new()
		world.services.Players = { LocalPlayer = player }
		local ends: { [string]: any } = {}
		local remotes: any = { About = self.remotes.About }
		for _, remote in { "Intents", "Events", "Packets", "Snapshots" } do
			ends[remote] = host.signal()
			remotes[remote] = {
				OnClientEvent = ends[remote],
				FireServer = function(_remote: any, ...: any)
					self.remotes[remote].OnServerEvent:fire(player, ...)
				end,
			}
		end
		machines[player] = ends
		world.load("roblox/shared/Remotes").wait = function(): any
			return remotes
		end
		local machine: any = { player = player, world = world, packets = {}, events = {} }
		machine.link = world.load("roblox/client/Link").new(function(packet: buffer)
			table.insert(machine.packets, packet)
		end, {
			textRefused = function(why: any)
				table.insert(machine.events, { "textRefused", why })
			end,
			textWaits = function(at: any)
				table.insert(machine.events, { "textWaits", at })
			end,
			notKept = function(file: any)
				table.insert(machine.events, { "notKept", file })
			end,
			said = function(text: any)
				table.insert(machine.events, { "said", text })
			end,
			told = function(text: any)
				table.insert(machine.events, { "told", text })
			end,
			mostSchematics = function(most: any)
				table.insert(machine.events, { "mostSchematics", most })
			end,
			schematicsBack = function(back: any)
				table.insert(machine.events, { "schematicsBack", back })
			end,
		})
		local reader = Api.packetReader()
		local enter = machine.link.enter
		function machine.link.enter(link: any, as: any)
			reader = Api.packetReader()
			enter(link, as)
		end
		function machine.read(data: buffer): any
			return reader:read(data)
		end
		function machine.confirm()
			local intent = reader:received()
			if intent ~= nil then
				machine.link:send(intent)
			end
		end
		return machine
	end
	function self.gone(player: any)
		machines[player] = nil
	end
	return self
end

return place
