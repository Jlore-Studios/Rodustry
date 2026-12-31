--!strict
-- Rodustry: original file (GPL-3.0).
-- A player and their window, for the specs of the Roblox layer's client: stand-ins for Roblox's services and for the
-- Instances whose events Lune lacks.

local assert = require("../assert")
local host = require("./host")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")

local Vector2 = roblox.Vector2

local players = {}

-- A TextBox with the parts the host uses. Like Roblox's, it tells of its text when that changes, at once.
local function newBox(): any
	local changed, text = host.signal(), ""
	local proxy: any
	local box: any = { FocusLost = host.signal(), focused = false, captures = 0 }
	function box.GetPropertyChangedSignal(_self: any, name: string): any
		assert.equal(name, "Text")
		return changed
	end
	function box.IsFocused(_self: any): boolean
		return box.focused
	end
	function box.CaptureFocus(_self: any)
		box.focused = true
		box.captures += 1
	end
	function box.ReleaseFocus(_self: any)
		box.focused = false
	end
	-- What a player does in it: writes at the cursor, which is after the mark, or takes the character before it.
	function box.write(what: string)
		assert.truthy(box.focused)
		proxy.Text = text .. what
	end
	proxy = setmetatable({}, {
		__index = function(_self: any, name: string): any
			return if name == "Text" then text else box[name]
		end,
		__newindex = function(_self: any, name: string, value: any)
			if name ~= "Text" then
				box[name] = value
			elseif value ~= text then
				text = value
				changed:fire()
			end
		end,
	})
	return proxy
end

local function newButton(): any
	return { ClassName = "TextButton", Activated = host.signal() }
end

export type Player = {
	world: any,
	parent: any,
	uis: any,
	boxes: { any },
	buttons: { any },
	assets: any,
	camera: any,
	edges: { number },
	bars: { number },
	free: { number }?,
	mouse: any,
	files: { [string]: string },
	asked: { string },
	-- The intents the client sent, what hears each as it comes, and the remotes that the server fires, by name.
	sent: { { [string]: any } },
	hear: ((intent: { [string]: any }) -> ())?,
	remotes: { [string]: any },
	about: { Value: string },
	-- What the place says of the way in and out (Remotes.Said).
	said: any,
	-- The files kept from the last visit, whether what changes is kept, and the changes, as the client sent them.
	kept: { [string]: buffer },
	saving: boolean,
	changes: { buffer },
	-- Whether the place has the schematics itself, and they were loaded: nil if it hasn't.
	listed: boolean?,
	-- How many schematics they may keep, by the place, and what hears that the client asks for more and returns the answer.
	most: any,
	more: ((adds: number) -> any)?,
	packs: { [string]: any },
	-- Whether Roblox lets them invite, what its window was opened with, what the server was asked for it and what it answers.
	invites: boolean,
	prompted: { { LaunchData: string? } },
	inviteAsked: { string },
	launchData: string?,
	-- Who else is in the place, as Players, the user ids of their friends, whom Roblox was asked about, and whom its window for a new friend
	-- was opened for.
	others: { any },
	friends: { [number]: boolean },
	friendsAsked: { number },
	befriended: { any },
	-- What the game told Roblox's own scripts, how often it tried, and how often that is too early.
	core: { [string]: any },
	coreAsked: number,
	coreLate: number,
	-- How many seconds the test's frames were together (clients), for one that has the client's os.clock go by them.
	seconds: number,
	-- Why they were sent out of the place, if they were.
	kicked: string?,
}

-- Roblox with a window of 200 by 100, whose top bar takes 10.
-- Roblox's services, with what the player does in the test's hands: player.uis' events, player.mouse, player.boxes (the
-- TextBoxes made, from the first) and player.buttons. player.files
-- is what the server has of the game's own files.
function players.setup(): Player
	local world = host.new()
	local player: any = { world = world, boxes = {}, buttons = {}, assets = Assets.new(), seconds = 0 }
	player.parent = roblox.Instance.new("Folder")
	player.camera = { ViewportSize = Vector2.new(200, 100) }
	-- What a phone's edges take of the screen, and what Roblox's own interface takes of the rest: left, top, right, bottom.
	-- camera.ViewportSize is the screen without the first.
	player.edges, player.bars = { 0, 0, 0, 0 }, { 0, 10, 3, 4 }
	-- What Roblox's own buttons take of its top bar, from the left and from the right. Nil for a Roblox that doesn't tell.
	player.free = nil
	player.mouse = Vector2.new(0, 0)
	local uis: any = {
		PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse,
		TouchEnabled = false,
		MouseEnabled = true,
		KeyboardEnabled = true,
		MouseIcon = "",
		GetMouseLocation = function(): any
			return player.mouse
		end,
	}
	for _, name in
		{ "InputBegan", "InputChanged", "InputEnded", "GamepadDisconnected", "WindowFocused", "WindowFocusReleased" }
	do
		uis[name] = host.signal()
	end
	-- What says that the player took up another thing to play with.
	uis.preferred = host.signal()
	function uis.GetPropertyChangedSignal(_self: any, _name: string): any
		return uis.preferred
	end
	function uis.GetStringForKeyCode(_self: any, key: any): string
		return key.Name
	end
	player.uis = uis
	world.services.UserInputService = uis
	world.services.GuiService = host.preferring(nil, {
		TouchControlsEnabled = true,
		MenuOpened = host.signal(),
		-- As Roblox's docs have it: a rectangle of the screen, from the corner of the part that nothing covers.
		GetInsetArea = function(_self: any, insets: any): any
			local size, edges, bars = player.camera.ViewportSize, player.edges, player.bars
			local left, top, right, bottom = -bars[1], -bars[2], size.X - bars[1], size.Y - bars[2]
			if insets == roblox.Enum.ScreenInsets.None then
				return roblox.Rect.new(left - edges[1], top - edges[2], right + edges[3], bottom + edges[4])
			end
			if insets == roblox.Enum.ScreenInsets.TopbarSafeInsets and player.free ~= nil then
				return roblox.Rect.new(player.free[1], top, right - player.free[2], 0)
			end
			if insets ~= roblox.Enum.ScreenInsets.CoreUISafeInsets then
				error("players: another part of the screen")
			end
			return roblox.Rect.new(0, 0, right - bars[3], bottom - bars[4])
		end,
	})

	world.services.AssetService = {}
	-- Whether Roblox lets this player invite others, the options that its window for it was opened with, and the server's part.
	player.invites, player.prompted = false, {}
	world.services.SocialService = {
		CanSendGameInviteAsync = function(_self: any, _player: any): boolean
			return player.invites
		end,
		PromptGameInvite = function(_self: any, _player: any, options: any)
			table.insert(player.prompted, if options ~= nil then { LaunchData = options.LaunchData } else {})
		end,
		GameInvitePromptClosed = host.signal(),
	}
	player.inviteAsked = {}
	world.replicated.RodustryInvite = {
		InvokeServer = function(_self: any, what: string): any
			table.insert(player.inviteAsked, what)
			return if what == "open" then player.launchData else nil
		end,
	}
	world.services.LocalizationService = { RobloxLocaleId = "en-us" }
	-- The server's answers, player.files, and what was asked for.
	player.files, player.asked = {}, {}
	world.replicated.RodustryFiles = {
		InvokeServer = function(_self: any, path: string): any
			table.insert(player.asked, path)
			-- As server/Files answers: all the names, a folder, or a file.
			if path == "*" then
				local names = {}
				for name in player.files do
					table.insert(names, name)
				end
				table.sort(names)
				return buffer.fromstring(table.concat(names, "\n"))
			elseif string.sub(path, -1) == "/" then
				local folder = {}
				for name, text in player.files do
					if string.sub(name, 1, #path) == path then
						folder[name] = buffer.fromstring(text)
					end
				end
				return folder
			end
			local text = player.files[path]
			return if text ~= nil then buffer.fromstring(text) else nil
		end,
	}
	-- Every character is half as wide as it is high. A line that is wider than the frame goes on in the next one.
	world.services.TextService = {
		GetTextSize = function(_self: any, text: string, size: number, _font: any, frame: any?): any
			local width, lines = 0, 0
			for _, line in string.split(text, "\n") do
				local wide = (utf8.len(line) :: number) * size / 2
				local most = if frame ~= nil and frame.X > 0 then frame.X else math.huge
				lines += math.max(1, math.ceil(wide / most))
				width = math.max(width, math.min(wide, most))
			end
			return Vector2.new(width, lines * size)
		end,
	}
	world.services.Players = {
		MaxPlayers = 12,
		PlayerAdded = host.signal(),
		PlayerRemoving = host.signal(),
		LocalPlayer = host.attributed({
			DisplayName = "Ana",
			UserId = 7,
			GetNetworkPing = function(): number
				return 0.05
			end,
			IsFriendsWithAsync = function(_self: any, id: number): boolean
				table.insert(player.friendsAsked, id)
				return player.friends[id] == true
			end,
			Kick = function(_self: any, why: string)
				player.kicked = why
			end,
		}),
		GetPlayers = function(_self: any): { any }
			local all = table.clone(player.others)
			table.insert(all, world.services.Players.LocalPlayer)
			return all
		end,
	}
	player.others, player.friends, player.friendsAsked, player.befriended = {}, {}, {}, {}
	player.core, player.coreAsked, player.coreLate = {}, 0, 0
	local friended: any =
		{ PlayerFriendedEvent = { Event = host.signal() }, PlayerUnfriendedEvent = { Event = host.signal() } }
	world.services.StarterGui = {
		GetCore = function(_self: any, name: string): any
			return friended[name]
		end,
		SetCore = function(_self: any, name: string, value: any)
			if name == "PromptSendFriendRequest" then
				table.insert(player.befriended, value)
				return
			end
			-- Roblox's own scripts may start later than the game's.
			player.coreAsked += 1
			if player.coreAsked <= player.coreLate then
				error(`SetCore: {name} has not been registered by the CoreScripts`)
			end
			player.core[name] = value
		end,
	}
	-- The remotes of the game: what the client sent, and what the server's do as they fire.
	player.sent, player.remotes, player.about = {}, {}, host.about()
	for _, name in { "Events", "Packets", "Snapshots" } do
		player.remotes[name] = host.signal()
	end
	player.said = { straight = false, leaves = false }
	world.load("roblox/shared/Remotes").said = function(): any
		return player.said
	end
	world.load("roblox/shared/Remotes").wait = function(): any
		local ends: any = {
			Intents = {
				FireServer = function(_self: any, data: buffer)
					local intent = world.load("roblox/shared/Plain").decode(data)
					table.insert(player.sent, intent)
					if player.hear ~= nil then
						player.hear(intent)
					end
				end,
			},
		}
		for name, signal in player.remotes do
			ends[name] = { OnClientEvent = signal }
		end
		-- What the server says of itself, once it has.
		ends.About = player.about
		return ends
	end
	-- The files the player kept, unless the server can't say, and the changes to them.
	player.kept, player.saving, player.changes = {}, true, {}
	local KeptFiles = world.load("roblox/shared/KeptFiles")
	world.replicated[KeptFiles.GET] = {
		InvokeServer = function(_self: any, number: any, adds: number): ...any
			if number == KeptFiles.MORE then
				return player.more(adds)
			end
			local chunks = KeptFiles.pack(player.kept)
			return chunks[number], #chunks, player.saving, nil, player.most, player.listed
		end,
	}
	world.replicated[KeptFiles.KEEP] = {
		FireServer = function(_self: any, chunk: buffer)
			table.insert(player.changes, chunk)
		end,
	}
	-- The content packs, by name.
	player.packs = {}
	world.replicated.RodustryPacks = {
		InvokeServer = function(_self: any, name: string?): any
			if name ~= nil then
				return player.packs[name]
			end
			local listed = {}
			for pack in player.packs do
				table.insert(listed, { name = pack, key = "*" })
			end
			return listed
		end,
	}
	world.task = {
		wait = function() end,
		spawn = function(run: (...any) -> (), ...: any)
			run(...)
		end,
	}
	function world.makers.BindableEvent(): any
		return { Event = host.signal() }
	end
	function world.makers.TextBox(): any
		local box = newBox()
		table.insert(player.boxes, box)
		return box
	end
	function world.makers.TextButton(): any
		local button = newButton()
		table.insert(player.buttons, button)
		return button
	end
	return player
end

-- An InputObject.
function players.event(kind: string, key: string?, x: number?, y: number?, z: number?): any
	return {
		UserInputType = { Name = kind },
		KeyCode = { Name = key or "Unknown" },
		Position = roblox.Vector3.new(x or 0, y or 0, z or 0),
	}
end

return players
