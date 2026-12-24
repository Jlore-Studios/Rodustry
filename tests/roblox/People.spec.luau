--!strict
-- Rodustry: original file (GPL-3.0).
-- The list of players in a server's world, with what Roblox knows of them (roblox/client/Friends), in the whole client.

local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local host = require("./host")
local KeyCode = require("../../src/core/arc/input/KeyCode") :: any
local keep = require("../keep")
local Player = require("../../src/core/entities/Player") :: any
local PlayerListFragment = require("../../src/core/ui/fragments/PlayerListFragment") :: any
local screens = require("./screens")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local visiting = require("./visiting")

type Shown = visiting.Shown

-- The names that the list shows, from the top, and each one's row.
local function rows(): ({ string }, { [string]: any })
	local names, of = {}, {}
	for _, row in Core.scene:find("players"):getChildren() do
		local frame = row:getChildren():first()
		table.insert(names, frame.name)
		of[frame.name] = row
	end
	return names, of
end

local function people(phone: boolean): (shown: Shown) -> ()
	return function(shown: Shown)
		local player = shown.player
		local services = player.world.services
		-- Another of the world's players, and who that is on Roblox. The world has some by another name than they are shown by.
		local function enters(name: string, id: number, friend: boolean, team: any?, admin: boolean?): any
			local user = Player.create()
			user.name, user.admin = name, admin == true
			user:add()
			user.team = team or Vars.player.team
			local one = host.attributed({ UserId = id, DisplayName = "Bo" })
			one:SetAttribute("RodustryName", name)
			player.friends[id] = friend
			table.insert(player.others, one)
			return one
		end
		services.Players.LocalPlayer:SetAttribute("RodustryName", "Ana")
		local bo, twin = enters("Bo", 11, false, nil, true), enters("@bo_2", 12, true, Team.crux)
		enters("Cy", 13, false)
		enters("Dee of the longest names", 14, true)
		shown.frame(3)
		assert.equal(Groups.player:size(), 5)
		assert.equal(player.friendsAsked, {})

		local function open(): any
			Vars.ui.listfrag:toggle()
			shown.frame(5)
			return Core.scene:find("playerlist")
		end
		local list = open()
		local names, of = rows()
		-- Friends first, then as upstream has it.
		assert.equal({ names[1], names[2], names[3] }, { "Dee of the longest names", "@bo_2", "Bo" })
		for name, row in of do
			local friend = name == "@bo_2" or name == names[1]
			assert.equal(row:find("friend") ~= nil, friend)
			assert.equal(row:find("befriend") ~= nil, not friend and name ~= "Ana")
		end
		local size: screens.Size = {
			width = if phone then 667 else 911,
			height = if phone then 375 else 416,
			edges = { 0, 0, 0, 0 },
			fingers = phone,
		}
		assert.equal(screens.look(list, size), {})

		-- Each is asked about once, however long it is open.
		shown.frame(120)
		local asked = table.clone(player.friendsAsked)
		table.sort(asked)
		assert.equal(asked, { 11, 12, 13, 14 })

		-- The picture is Roblox's own.
		local pictures = {}
		for _, object in player.parent:GetDescendants() do
			if object.ClassName == "ImageLabel" and object.Visible then
				-- Lune has no value for an image that wasn't set.
				local ok, image = pcall(function(): string
					return object.Image
				end)
				if ok then
					pictures[image] = true
				end
			end
		end
		assert.equal(pictures["rbxthumb://type=AvatarHeadShot&id=14&w=100&h=100"], true)

		-- Only a press opens Roblox's window, also a slow one: the list is made anew three times a second.
		assert.equal(player.befriended, {})
		local function press(name: string, frames: number)
			local _, now = rows()
			local button = now[name]:find("befriend")
			local x, y = visiting.middle(button)
			Core.scene:touchDown(x, y, 0, KeyCode.mouseLeft)
			shown.frame(frames)
			Core.scene:touchUp(x, y, 0, KeyCode.mouseLeft)
			shown.frame(2)
		end
		list = Core.scene:find("playerlist")
		for name, frames in { Cy = 2, Bo = 30 } do
			local _, now = rows()
			local pane = now[name].parent.parent
			local under = now[name].parent:getHeight() - now[name].y - now[name]:getHeight()
			pane:setScrollYForce(math.min(under, pane:getMaxY()))
			-- No wheel and no finger did that, so the list has its turn within a fifth of a second (Panes.LONG).
			shown.frame(15)
			press(name, frames)
		end
		assert.equal(#player.befriended, 2)

		-- Who becomes a friend, in whichever window, is one here.
		services.StarterGui:GetCore("PlayerFriendedEvent").Event:fire(bo)
		services.StarterGui:GetCore("PlayerUnfriendedEvent").Event:fire(twin)
		shown.frame(30)
		names, of = rows()
		assert.equal({ of.Bo:find("friend") ~= nil, of["@bo_2"]:find("befriend") ~= nil }, { true, true })

		-- Somebody whom Roblox knows nothing of is as upstream has them.
		services.Players.PlayerRemoving:fire(bo)
		table.remove(player.others, 1)
		shown.frame(30)
		_, of = rows()
		assert.equal({ of.Bo:find("friend"), of.Bo:find("befriend") }, {})
	end
end

return keep({ Core, Vars, FileSystem, PlayerListFragment }, {
	["friends are first, each has their picture, and others can be asked, at a computer"] = visiting.playing(
		false,
		false,
		people(false)
	),
	["friends are first, each has their picture, and others can be asked, on a phone"] = visiting.playing(
		true,
		false,
		people(true)
	),
})
