--!strict
-- Rodustry: original file (GPL-3.0).
-- The names in Roblox's chat window, where players talk: each in the style that the place gave the player (docs/API.md, "Name
-- styles"). The window shows a line as it came, so a style that moves stands still there.
--
--   ChatNames.show(TextChatService, styles)       styles: NameStyles.read's
--
-- The server puts what the place gave a player on their Player, as attributes. So the chat has it in the main menu too, where the
-- game knows nobody.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NameStyles =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("net"):WaitForChild("NameStyles")) :: any
local Said = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Remotes")) :: any

local ChatNames = {}

-- What stands before a message of this player's, in rich text, or nil if it is as Roblox has it.
function ChatNames.prefix(player: Player, styles: any): string?
	local style = styles[player:GetAttribute(Said.NAME_STYLE)]
	if style == nil then
		return nil
	end
	return `{NameStyles.rich(player.DisplayName, style)}:`
end

-- A place without a name style leaves the service as it is, which has room for one such function.
function ChatNames.show(service: TextChatService, styles: any)
	if next(styles) == nil then
		return
	end
	service.OnIncomingMessage = function(message: TextChatMessage): TextChatMessageProperties?
		local source = message.TextSource
		local player = if source then Players:GetPlayerByUserId(source.UserId) else nil
		local prefix = if player ~= nil then ChatNames.prefix(player, styles) else nil
		if prefix == nil then
			return nil
		end
		local properties = Instance.new("TextChatMessageProperties")
		properties.PrefixText = prefix
		return properties
	end
end

return ChatNames
