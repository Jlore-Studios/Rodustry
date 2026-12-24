--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign that a player plays alone, from one visit of the place to the next: the whole client twice, and between the
-- two only what the first had kept (HostFiles). The client reads its saves while it still loads.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local keep = require("../keep")
local players = require("./players")
local Vars = require("../../src/core/Vars") :: any

local MAP = "maps/serpulo/groundZero.msav"

type Files = { [string]: buffer }

-- A visit by someone who has these files from the one before. Returns what they have after it.
local function visit(kept: Files, play: (shown: clients.Shown) -> ()): Files
	local out = table.clone(kept)
	clients.playing(false, function(shown)
		local player = shown.player
		shown.load()
		play(shown)
		local load = player.world.load
		local reader, KeptFiles = load("roblox/shared/Frames").Reader.new(), load("roblox/shared/KeptFiles")
		for _, chunk in player.changes do
			for _, packet in reader:read(chunk) do
				local change = KeptFiles.change(packet)
				out[change.name] = change.bytes
			end
		end
	end, function(player: players.Player)
		player.files = table.clone(player.files)
		player.files[MAP] = fs.readFile("upstream/mindustry/core/assets/" .. MAP)
		player.kept = kept
	end)()
	return out
end

return keep({ Core, Vars, FileSystem }, {
	["a player's bases are there on their next visit"] = function()
		local function ground(): any
			return Vars.content:sector("groundZero").sector
		end
		local function copper(): any
			return Vars.player.team:core().items, Vars.content:item("copper")
		end
		local function go(shown: clients.Shown)
			Vars.control:playSector(ground())
			shown.frame(60)
			assert.equal(rawequal(Vars.state:getSector(), ground()), true)
		end
		local kept = visit({}, function(shown)
			assert.equal(ground():hasBase(), false)
			go(shown)
			local items, item = copper()
			items:set(item, 1234)
			Vars.control.saves:getCurrent():save()
			-- What has changed is handed out every ten seconds.
			shown.frame(660)
		end)
		assert.equal(kept[`saves/sector-serpulo-170.msav`] ~= nil, true)
		visit(kept, function(shown)
			assert.equal({ ground():hasBase(), ground().info.attempts }, { true, 1 } :: { any })
			go(shown)
			local items, item = copper()
			assert.truthy(items:get(item) >= 1234, `{items:get(item)} copper`)
			assert.equal(ground().info.attempts, 1)
		end)
	end,
})
