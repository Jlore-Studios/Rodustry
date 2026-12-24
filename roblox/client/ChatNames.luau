--!strict
-- Rodustry: original file (GPL-3.0).
-- The names in Roblox's chat window, where players talk: each in the style and with the title that the place gave the player
-- (docs/API.md, "Name styles" and "Titles"). The window shows a line as it came, so a style that moves stands still there.
--
--   ChatNames.show(TextChatService, styles)       styles: NameStyles.read's
--
-- The server puts what the place gave a player on their Player, as attributes. So the chat has it in the main menu too, where the
-- game knows nobody.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local net = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("net")
local NameStyles = require(net:WaitForChild("NameStyles")) :: any
local Remotes = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Remotes")) :: any
local Title = require(net:WaitForChild("Title")) :: any

local ChatNames = {}

-- What stands before a message of this player's, in rich text, or nil if it is as Roblox has it.
function ChatNames.prefix(player: Player, styles: any): string?
	local style, title = styles[player:GetAttribute(Remotes.NAME_STYLE)], player:GetAttribute(Remotes.TITLE)
	if style == nil and title == nil then
		return nil
	end
	local name = if style ~= nil then NameStyles.rich(player.DisplayName, style) else Title.plain(player.DisplayName)
	return if title ~= nil then `{name} {Title.rich(title)}:` else `{name}:`
end

-- The service has room for one function that says how a message is shown. A place without name styles, where nobody has had a title
-- yet, keeps it for its own.
function ChatNames.show(service: TextChatService, styles: any)
	local shown = false
	local function start()
		if shown then
			return
		end
		shown = true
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
	if next(styles) ~= nil then
		start()
		return
	end
	local function watch(player: Player)
		if player:GetAttribute(Remotes.TITLE) ~= nil then
			start()
		end
		player:GetAttributeChangedSignal(Remotes.TITLE):Connect(start)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return ChatNames
