--!strict
-- Rodustry: original file (GPL-3.0).
-- The owner of a campaign that a server plays, for the specs with the server and the whole client. The server plays first
-- (serving.luau), and is asked for just what the client is seen to ask for after it.
local Api = require("../../src/api")
local assert = require("../assert")
local baseparts = require("../baseparts")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign")
local OwnerCampaign = require("../../src/view/OwnerCampaign")
local roblox: any = require("@lune/roblox")
local screens = require("./screens")
local serving = require("./serving")
local Vars = require("../../src/core/Vars") :: any

local ASSETS = "upstream/mindustry/core/assets/"

local owning = {}

-- What the server fired, tick by tick, by moment.
export type Moments = { [string]: { { serving.Fired } } }

local function read(path: string): buffer?
	if string.sub(path, 1, 5) == "maps/" and fs.isFile(ASSETS .. path) then
		return buffer.fromstring(fs.readFile(ASSETS .. path))
	end
	return baseparts.read(path)
end

local function rounds(): any
	return { campaign = {}, planets = { "serpulo" }, seed = 1 }
end

-- A new campaign on a server, whose owner is Ana. during(name, ticks) keeps what the server fires from the last moment's
-- end on. enter(name) is that for when Ana's client has a new world.
function owning.serve(play: (
	served: serving.Served,
	during: (name: string, ticks: number) -> (),
	enter: (name: string, first: { serving.Fired }?) -> ()
) -> ()): Moments
	local before = FileSystem.current.resource
	Api.useFiles(read)
	local ok, out = pcall(serving.play, rounds, function(served: serving.Served): any
		local all: Moments = {}
		local function keep(name: string, ticks: number, first: { serving.Fired })
			local now = { first }
			for _ = 1, ticks do
				table.insert(now, served.tick())
			end
			all[name] = now
		end
		play(served, function(name: string, ticks: number)
			keep(name, ticks, served.take())
		end, function(name: string, first: { serving.Fired }?)
			local world = first or served.take()
			served.ana.link:send({ type = "connectConfirm" })
			keep(name, 40, world)
		end)
		served.game.world:close()
		return all
	end, { "Ana" })
	Api.useFiles(before)
	if not ok then
		error(out, 0)
	end
	return out
end

-- straight: Ana is at a phone or a computer with a window of this size, and goes into the world by herself, as with
-- Server.start's `straight`.
export type Straight = { phone: boolean, width: number, height: number }

-- Runs a test with Ana's client, on its way into the campaign. during(name) shows it what the server fired then.
function owning.client(
	all: Moments,
	test: (shown: clients.Shown, during: (name: string) -> ()) -> (),
	straight: Straight?
)
	clients.playing(straight ~= nil and straight.phone, function(shown: clients.Shown)
		if straight ~= nil then
			shown.player.camera.ViewportSize = roblox.Vector2.new(straight.width, straight.height)
			shown.player.bars = { 0, 58, 0, 0 }
		end
		shown.load()
		if straight == nil then
			shown.frame(30)
			Vars.ui.join:connect("roblox", Vars.port)
		else
			-- The next screen's frames, and that this is all it takes.
			shown.frame(10)
		end
		shown.frame(5)
		local function during(name: string)
			serving.show(shown.player, shown.frame, all[name])
		end
		during("joined")
		assert.equal(OwnedCampaign.ask ~= nil, true)
		table.clear(shown.player.sent)
		local ok, err = xpcall(test, debug.traceback, shown, during)
		-- Whoever is an owner stays one until they leave, and the next spec would be one too.
		Vars.net.provider:lost("timeout")
		shown.frame(30)
		assert.equal(OwnerCampaign.isOwner(), false)
		if not ok then
			error(err, 0)
		end
	end, function(player)
		local files = table.clone(player.files)
		files["bundles/bundle.properties"] = fs.readFile(ASSETS .. "bundles/bundle.properties")
		player.files = files
		if straight ~= nil then
			player.said = { straight = true, leaves = false }
			screens.letters(player)
		end
	end)()
end

-- What the client has asked the server for since, of this type.
function owning.sent(shown: clients.Shown, kind: string): { any }
	local out = {}
	for _, intent in shown.player.sent do
		if intent.type == kind then
			table.insert(out, intent)
		end
	end
	table.clear(shown.player.sent)
	return out
end

-- Presses the button of a dialog that has this text of the bundle's.
function owning.press(dialog: any, text: string)
	for _, button in dialog.buttons:getChildren() do
		if button.getText ~= nil and button:getText() == Core.bundle:get(text) then
			assert.equal(button:isDisabled(), false)
			button:fireClick()
			return
		end
	end
	error(`no button {text}`)
end

return owning
