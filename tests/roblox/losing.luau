--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what comes after a sector of a campaign on a server: the server plays with several players, and what it fired at
-- each is shown to their whole client afterwards (serving.luau, owning.luau).
--
--   losing.serve({ "Ana" }, function(it) ... end)     returns what was fired: by moment, by player, tick by tick
--   losing.client(all, "Bo", { "lost" }, function(shown, during) ... end)      Bo's client, which joins with these moments
local Api = require("../../src/api")
local clients = require("./clients")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local hostcampaign = require("../hostcampaign")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local screens = require("./screens")
local serving = require("./serving")
local Vars = require("../../src/core/Vars") :: any

local BUNDLE = "upstream/mindustry/core/assets/bundles/bundle.properties"

local losing = {}

export type Moments = { [string]: { [string]: { { serving.Fired } } } }

export type Losing = {
	served: serving.Served,
	-- Has the server play so many ticks, and keeps what it fires from the last moment's end on.
	during: (name: string, ticks: number) -> (),
	-- A player comes to the world as it is.
	enter: (name: string) -> (),
	-- Whoever is there answers that they have loaded the world they were sent.
	arrive: () -> (),
	-- What a player's client sends.
	send: (name: string, intent: any) -> (),
}

-- owners: whose campaign it is. Ana is there from the start.
function losing.serve(owners: { string }, play: (it: Losing) -> ()): Moments
	local before = FileSystem.current.resource
	Api.useFiles(hostcampaign.read)
	local ok, out = pcall(serving.play, function(): any
		return { campaign = {}, planets = { "serpulo" }, seed = 1 }
	end, function(served: serving.Served): any
		local all: Moments = {}
		local machines: { [string]: any } = { Ana = served.ana }
		local it: any = { served = served }
		function it.during(name: string, ticks: number)
			local by: { [string]: { { serving.Fired } } } = {}
			for who in machines do
				by[who] = {}
			end
			local function keep(fired: { serving.Fired })
				for who, machine in machines do
					local own = {}
					for _, one in fired do
						if one.player == machine.player then
							table.insert(own, one)
						end
					end
					table.insert(by[who], own)
				end
			end
			keep(served.take())
			for _ = 1, ticks do
				keep(served.tick())
				for who, machine in machines do
					if who ~= "Ana" then
						for _, data in machine.packets do
							assert(machine.read(data) ~= nil, "a packet that can't be read")
						end
						table.clear(machine.packets)
						machine.confirm()
					end
				end
			end
			all[name] = by
		end
		function it.enter(name: string)
			local machine = served.it.machine(string.lower(name), name)
			machines[name] = machine
			machine.link:enter({ color = "ff8000" })
		end
		function it.arrive()
			for _, machine in machines do
				machine.link:send({ type = "connectConfirm" })
			end
		end
		function it.send(name: string, intent: any)
			machines[name].link:send(intent)
		end
		play(it)
		served.game.world:close()
		return all
	end, owners)
	Api.useFiles(before)
	if not ok then
		error(out, 0)
	end
	return out
end

-- phone: at a phone, and else at a computer with a low window.
function losing.client(
	all: Moments,
	name: string,
	joins: { string },
	test: (shown: clients.Shown, during: (moment: string) -> ()) -> (),
	phone: boolean?
)
	clients.playing(phone == true, function(shown: clients.Shown)
		shown.player.camera.ViewportSize = if phone then roblox.Vector2.new(720, 360) else roblox.Vector2.new(911, 416)
		shown.player.bars = { 0, 58, 0, 0 }
		shown.load()
		shown.frame(30)
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		local function during(moment: string)
			serving.show(shown.player, shown.frame, all[moment][name])
		end
		for _, moment in joins do
			during(moment)
		end
		table.clear(shown.player.sent)
		local ok, err = xpcall(test, debug.traceback, shown, during)
		Vars.net.provider:lost("timeout")
		shown.frame(30)
		assert(OwnedCampaign.ask == nil, "nobody is an owner any more")
		if not ok then
			error(err, 0)
		end
	end, function(player: players.Player)
		local files = table.clone(player.files)
		files["bundles/bundle.properties"] = fs.readFile(BUNDLE)
		player.files = files
		screens.letters(player)
	end)()
end

-- The texts of a dialog's buttons, in order.
function losing.buttons(dialog: any): { string }
	local out = {}
	for _, button in dialog.buttons:getChildren() do
		table.insert(out, button:getText())
	end
	return out
end

return losing
