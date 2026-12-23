--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/WorldReloader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a player's fields are set as this port's Player has them; a host may rest before each player's world and while it is packed.

-- Handles player state for sending to every connected player
local Call = require("../gen/Call") :: any
local DeflaterOutputStream = require("../java/DeflaterOutputStream")
local Groups = require("../gen/Groups")
local Seq = require("../arc/struct/Seq")
local Threads = require("../arc/util/Threads")
local Vars = require("../Vars")

local WorldReloader = {}
WorldReloader.__index = WorldReloader

type Fields = {
	players: Seq.Seq,
	wasServer: boolean,
	began: boolean,
}
export type WorldReloader = typeof(setmetatable({} :: Fields, WorldReloader))

function WorldReloader.new(): WorldReloader
	return setmetatable({ players = Seq.new(), wasServer = false, began = false }, WorldReloader)
end

-- Begins reloading the world. Sends world begin packets to each user and stores player state. If the current client is
-- not a server, this resets state and disconnects.
function WorldReloader.begin(self: WorldReloader)
	-- don't begin twice
	if self.began then
		return
	end

	self.wasServer = Vars.net:server()
	if self.wasServer then
		self.players:clear()

		for _, p in Groups.player do
			if not p:isLocal() then
				self.players:add(p)
				p:clearUnit()
			end
		end

		Vars.logic:reset()

		Call.worldDataBegin()
	else
		if Vars.net:client() then
			Vars.net:reset()
		end
		Vars.logic:reset()
	end

	self.began = true
end

-- Ends reloading the world. Sends world data to each player. If the current client was not a server, does nothing.
-- (Upstream's method `end`, a Luau keyword.)
function WorldReloader.end_(self: WorldReloader)
	if self.wasServer then
		for _, p in self.players do
			Threads.rest()
			if p.con ~= nil then
				local wasAdmin = p.admin
				p:reset()
				p.admin = wasAdmin
				if Vars.state.rules.pvp then
					-- an iterator of its own in Java, since assignTeam can go over the players as this loop does
					p:setTeam(Vars.netServer:assignTeam(p, self.players))
				end
				DeflaterOutputStream.withRest(Threads.rest, function()
					Vars.netServer:sendWorldAndAssets(p)
				end)
			end
		end
	end
end

return WorldReloader
