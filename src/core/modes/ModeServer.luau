--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts one of Rodustry's modes on a server: Vars.netServer's players join and leave it, get its teams, and have what they
-- do checked by its guard, if it has one. start() begins a round with everyone who is connected, as upstream's servers
-- change maps (WorldReloader): each is sent the new world, and is back once their client confirms it.
--
-- A player joins as their client confirms the first world (EventType.PlayerJoin), so one who never does holds no place.
-- Until then they are of the derelict team, which is what a spectator is.
local Events = require("../arc/Events")
local EventType = require("../game/EventType")

local ModeServer = {}
ModeServer.__index = ModeServer

-- What a mode has for it: HexPvp and TowerDefense do. teamOf is derelict for who isn't playing.
export type Mode = {
	start: (self: any, which: number?) -> (),
	stop: (self: any) -> (),
	join: (self: any, player: any) -> any,
	leave: (self: any, player: any) -> (),
	teamOf: (self: any, player: any) -> any,
	guard: any?,
}

export type ModeServer = typeof(setmetatable(
	{} :: {
		mode: Mode,
		server: any,
		-- The server's own way to give out teams, for when the mode is taken off.
		assigner: any,
		filter: ((action: any) -> boolean)?,
		drop: () -> (),
	},
	ModeServer
))

local function vars(): any
	return (require :: any)("../Vars")
end

function ModeServer.new(mode: any): ModeServer
	local server = vars().netServer
	local guard = mode.guard
	local filter = if guard == nil
		then nil
		else function(action: any): boolean
			return guard:allow(action)
		end
	local self = setmetatable({
		mode = mode,
		server = server,
		assigner = server.assigner,
		filter = filter,
		drop = Events.collect(function()
			Events.on(EventType.PlayerJoin, function(e: any)
				mode:join(e.player)
			end)
			Events.on(EventType.PlayerLeave, function(e: any)
				mode:leave(e.player)
			end)
		end),
	}, ModeServer)
	server.assigner = function(player: any): any
		return mode:teamOf(player)
	end
	if filter ~= nil then
		server.admins:addActionFilter(filter)
		server.admins.planWaits = function(player: any, tile: any, plan: any): boolean
			return guard:waits(player:uuid(), tile, plan)
		end
	end
	return self
end

-- Starts a round. `which` is the mode's: HexPvp's seed, or TowerDefense's map.
function ModeServer.start(self: ModeServer, which: number?)
	local reloader = (require :: any)("../net/WorldReloader").new()
	reloader:begin()
	self.mode:start(which)
	reloader:end_()
end

-- Takes the mode off the server and the game.
function ModeServer.stop(self: ModeServer)
	self.drop()
	self.server.assigner = self.assigner
	if self.filter ~= nil then
		self.server.admins.actionFilters:remove(self.filter)
		self.server.admins.planWaits = nil
	end
	self.mode:stop()
end

return ModeServer
