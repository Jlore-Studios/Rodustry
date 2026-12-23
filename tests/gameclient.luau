--!strict
-- Rodustry: original file (GPL-3.0).
-- A client for the specs of the API's worlds: play() has one in a game of its own, on what a server sent it, and seen()
-- is what either of them has of the game.
local Api = require("../src/api")
local Appearances = require("../src/view/Appearances")
local Core: any = require("../src/core/arc/Core")
local Events = require("../src/core/arc/Events")
local EventType = require("../src/core/game/EventType")
local Groups: any = require("../src/core/gen/Groups")
local MockApplication = require("../src/core/arc/mock/MockApplication") :: any
local MockSettings = require("../src/core/arc/mock/MockSettings") :: any
local Net = require("../src/core/net/Net")
local NetClient = require("../src/core/core/NetClient") :: any
local Player = require("../src/core/entities/Player") :: any
local Team: any = require("../src/core/game/Team")
local Universe = require("../src/core/game/Universe")
local Vars: any = require("../src/core/Vars")
local assert = require("./assert")
local savefiles = require("./savefiles")

local gameclient = {}

-- What a client is told of the game: the wave, each unit, and what the cores hold.
function gameclient.seen(): any
	local units = {}
	for _, unit in Groups.unit do
		-- A client's unit glides to where it was told to be.
		if Vars.net:client() then
			unit:snapSync()
		end
		table.insert(units, { unit.id, unit.type.name, unit.team.id, unit.x, unit.y, unit.health } :: { any })
	end
	table.sort(units, function(a: any, b: any)
		return a[1] < b[1]
	end)
	local cores = {}
	for _, team in Team.all do
		local core = team:core()
		if core == nil then
			continue
		end
		table.insert(cores, { team.id, core.tile.x, core.tile.y, core.items:get(Vars.content:item("copper")) })
	end
	local state = Vars.state
	return { units = units, cores = cores, wave = state.wave, wavetime = state.wavetime, enemies = state.enemies }
end

-- Whatever it is asked, it does nothing.
local function silent(): any
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end

-- A client in a game of its own, which is given what the server sent up to each of a few moments, and has its game then
-- (look, if there is one, looks at more of it).
-- read is what it reads them with: readPacket if nil. What that says nil of is left out.
function gameclient.play(
	moments: { { sent: { any }, game: any?, look: (() -> ())? } },
	check: (loads: number, confirmed: number, appearances: Appearances.Appearances) -> (),
	read: ((data: buffer) -> any)?
)
	local client = savefiles.inGame({
		client = function()
			local confirmed, posted = 0, {}
			Core.app = MockApplication.new()
			Core.app.post = function(_: any, later: () -> ())
				table.insert(posted, later)
			end
			Core.settings = MockSettings.new()
			Vars.universe = Universe.new()
			local provider: any = setmetatable({}, Net.NetProvider)
			function provider.sendClient(_: any, packet: any)
				confirmed += if packet.call == "connectConfirm" then 1 else 0
			end
			function provider.disconnectClient() end
			Vars.net = Net.new(provider)
			Vars.ui = setmetatable({ loadfrag = silent(), join = silent(), chatfrag = silent() }, {
				__index = function()
					return function() end
				end,
			})
			Vars.netClient = NetClient.new()
			local appearances = Appearances.listen(Vars.netClient)
			Vars.player = Player.create()
			Vars.player.name = "Ana"
			Vars.net:setClientConnected()
			Vars.netClient:beginConnecting()
			local loads = 0
			Events.on(EventType.WorldLoadEvent, function()
				loads += 1
			end)
			for i, moment in moments do
				for _, one in moment.sent do
					Vars.net:handleClientReceived((read or Api.readPacket)(one.data))
					local all = posted
					posted = {}
					for _, later in all do
						later()
					end
				end
				if moment.game ~= nil then
					assert.equal(gameclient.seen(), moment.game, `moment {i}`)
				end
				if moment.look ~= nil then
					moment.look()
				end
			end
			check(loads, confirmed, appearances)
			Vars.net:disconnect()
		end,
	})
	client.client()
end

return gameclient
