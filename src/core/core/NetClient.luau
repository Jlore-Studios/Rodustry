--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/NetClient.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the chat, which a server runs too; no client.

-- What a client does with the packets it is sent. A server runs two of its methods as well: sendMessage, for a chat
-- that its own player sees, and sendChatMessage, for what a player says.
--
-- sendMessage(message) and sendMessage(message, unformatted, playersender) are one method. The chat's sound isn't
-- played: sounds wait for their license.
--
-- Not yet ported: everything else, which is a client's.
local CommandHandler = require("../arc/util/CommandHandler")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local JavaString = require("../java/JavaString")
local Log = require("../arc/util/Log")
local Packets = require("../net/Packets")
local Time = require("../arc/util/Time")
local ValidateException = require("../net/ValidateException")

local ResponseType = CommandHandler.ResponseType

local NetClient = {}

local Vars: any
local function vars(): any
	Vars = Vars or (require :: any)("../Vars")
	return Vars
end

-- A message, already formatted, for the chat. With a sender, their raw text shows over their head.
function NetClient.sendMessage(message: string?, unformatted: string?, playersender: any?)
	if vars().ui ~= nil then
		Vars.ui.chatfrag:addMessage(message)
	end

	if playersender ~= nil and unformatted ~= nil then
		-- display raw unformatted text above player head
		playersender.lastText = unformatted
		playersender.textFadeTime = 1

		Events.fire(EventType.PlayerChatEvent.new(playersender, unformatted))
	end
end

-- called when a server receives a chat message from a player
function NetClient.sendChatMessage(player: any, message: string?)
	local netServer = vars().netServer
	local con = if player ~= nil then player.con else nil

	-- do not receive chat messages from clients that are too young or not registered
	if
		Vars.net:server()
		and con ~= nil
		and (Time.timeSinceMillis(con.connectTime) < 500 or not con.hasConnected or not player:isAdded())
	then
		return
	end

	local Config = (require :: any)("../net/Administration").Config

	-- detect and kick for foul play
	if con ~= nil and not con.chatRate:allow(2000, Config.chatSpamLimit:num()) then
		con:kick(Packets.KickReason.kick)
		con:blacklist()
		return
	end

	if message == nil then
		return
	end

	if JavaString.length(message) > Vars.maxTextLength then
		error(ValidateException.new(player, "Player has sent a message above the text limit."), 0)
	end

	local text: string? = (string.gsub(message, "\n", ""))

	Events.fire(EventType.PlayerChatEvent.new(player, text))

	-- log commands before they are handled
	local prefix = netServer.clientCommands:getPrefix()
	if string.sub(text :: string, 1, #prefix) == prefix and Config.logCommands:bool() then
		-- log with brackets
		Log.info("<&fi@: @&fr>", { `&lk{player:plainName()}`, `&lw{text}` })
	end

	-- check if it's a command
	local response = netServer.clientCommands:handleMessage(text, player)
	if response.type == ResponseType.noCommand then -- no command to handle
		text = netServer.admins:filterMessage(player, text)
		-- suppress chat message if it's filtered out
		if text == nil then
			return
		end

		-- special case; graphical server needs to see its message
		if not Vars.headless then
			NetClient.sendMessage(netServer.chatFormatter(player, text), text, player)
		end

		-- server console logging
		Log.info("&fi@: @", { `&lc{player:plainName()}`, `&lw{text}` });

		-- invoke event for all clients but also locally
		-- this is required so other clients get the correct name even if they don't know who's sending it yet
		(require :: any)("../gen/Call").sendMessage(netServer.chatFormatter(player, text), text, player)
	elseif response.type ~= ResponseType.valid then
		-- a command was sent, now get the output
		local out = netServer.invalidHandler(player, response)
		if out ~= nil then
			player:sendMessage(out)
		end
	end
end

function NetClient.ping(player: any, sentAt: any)
	(require :: any)("../gen/Call").pingResponse(player.con, sentAt)
end

return NetClient
