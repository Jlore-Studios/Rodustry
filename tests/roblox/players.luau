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
	mouse: any,
	files: { [string]: string },
	asked: { string },
}

-- Roblox with a window of 200 by 100, whose top bar takes 10.
-- Roblox's services, with what the player does in the test's hands: player.uis' events, player.mouse, player.boxes (the
-- TextBoxes made, from the first) and player.buttons. player.files
-- is what the server has of the game's own files.
function players.setup(): Player
	local world = host.new()
	local player: any = { world = world, boxes = {}, buttons = {}, assets = Assets.new() }
	player.parent = roblox.Instance.new("Folder")
	player.camera = { ViewportSize = Vector2.new(200, 100) }
	player.mouse = Vector2.new(0, 0)
	local uis: any = {
		TouchEnabled = false,
		MouseEnabled = true,
		KeyboardEnabled = true,
		MouseIcon = "",
		GetMouseLocation = function(): any
			return player.mouse
		end,
	}
	for _, name in { "InputBegan", "InputChanged", "InputEnded", "WindowFocused", "WindowFocusReleased" } do
		uis[name] = host.signal()
	end
	player.uis = uis
	world.services.UserInputService = uis
	world.services.GuiService = {
		GetGuiInset = function(): (any, any)
			return Vector2.new(0, 10), Vector2.new(3, 4)
		end,
	}
	world.services.AssetService = {}
	world.services.LocalizationService = { RobloxLocaleId = "en-us" }
	-- The server's answers, player.files, and what was asked for.
	player.files, player.asked = {}, {}
	world.replicated.RodustryFiles = {
		InvokeServer = function(_self: any, path: string): buffer?
			table.insert(player.asked, path)
			local text = player.files[path]
			return if text ~= nil then buffer.fromstring(text) else nil
		end,
	}
	-- Every character is half as wide as it is high.
	world.services.TextService = {
		GetTextSize = function(_self: any, text: string, size: number): any
			return Vector2.new((utf8.len(text) :: number) * size / 2, size)
		end,
	}
	world.services.Players = {
		LocalPlayer = {
			Kick = function(_self: any, why: string)
				player.kicked = why
			end,
		},
	}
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
