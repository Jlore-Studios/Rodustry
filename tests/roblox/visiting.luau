--!strict
-- Rodustry: original file (GPL-3.0).
-- The whole client (clients.luau) in a server's world, with upstream's texts, at a computer with a low window or on a phone.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local fs = require("@lune/fs")
local players = require("./players")
local roblox: any = require("@lune/roblox")
local rounds = require("../../roblox/server/Rounds")
local screens = require("./screens")
local serving = require("./serving")
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any

export type Shown = clients.Shown

local visiting = {}

local BUNDLE = "upstream/mindustry/core/assets/bundles/bundle.properties"

-- What the server fires at a player who enters, in each of so many ticks.
local ticks: { { serving.Fired } }? = nil
local function world(): { { serving.Fired } }
	local out = ticks
		or serving.play(rounds, function(served: serving.Served): any
			local by: { { serving.Fired } } = { served.take() }
			served.ana.link:send({ type = "connectConfirm" })
			for i = 1, 20 do
				by[i + 1] = served.tick()
			end
			return by
		end)
	ticks = out
	return out
end

-- The middle of an element, in the window's pixels from the left top corner, as the pointer is told.
function visiting.middle(element: any): (number, number)
	local box = screens.boxOf(element)
	local at = Core.scene:stageToScreenCoordinates(Vec2.new((box.left + box.right) / 2, (box.bottom + box.top) / 2))
	return at.x, Core.graphics:getHeight() - at.y
end

-- A client in a server's world, with upstream's texts. can: whether Roblox lets the player invite. paused, robloxList: the place's. ready: what else the
-- player has before their client starts.
function visiting.playing(
	phone: boolean,
	can: boolean,
	test: (shown: Shown) -> (),
	paused: { string }?,
	robloxList: boolean?,
	ready: ((player: players.Player) -> ())?
): () -> ()
	return function()
		local by = world()
		clients.playing(phone, function(shown: Shown)
			shown.player.camera.ViewportSize = if phone
				then roblox.Vector2.new(667, 375)
				else roblox.Vector2.new(911, 416)
			shown.player.bars = { 0, 58, 0, 0 }
			shown.load()
			shown.frame(30)
			Vars.ui.join:connect("roblox", Vars.port)
			shown.frame(5)
			serving.show(shown.player, shown.frame, by)
			shown.frame(10)
			assert.equal({ Vars.state:isGame(), Vars.net:client() }, { true, true })
			test(shown)
		end, function(player: players.Player)
			local files = table.clone(player.files)
			files["bundles/bundle.properties"] = fs.readFile(BUNDLE)
			player.files, player.invites = files, can
			player.said = { straight = false, leaves = false, paused = paused, robloxList = robloxList }
			screens.letters(player)
			if ready ~= nil then
				ready(player)
			end
		end)()
	end
end

return visiting
