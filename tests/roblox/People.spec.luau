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
local UI = require("../../src/core/core/UI") :: any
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

-- The labels under a player's name in their row.
local function labels(name: string): { any }
	local _, of = rows()
	local out = {}
	local first = of[name]:find("stats")
	for _, label in if first ~= nil then first.parent:getChildren() else {} :: any do
		if label.name == "stats" then
			table.insert(out, label)
		end
	end
	return out
end

local function under(name: string): { string }
	local out = {}
	for i, label in labels(name) do
		out[i] = label:getText()
	end
	return out
end

local function stat(player: any, class: string, name: string, value: any): any
	local folder = player:FindFirstChild("leaderstats")
	if folder == nil then
		folder = host.child("Folder")
		folder.Name, folder.Parent = "leaderstats", player
	end
	local made = host.child(class)
	made.Name, made.Value, made.Parent = name, value, folder
	return made
end

local function values(phone: boolean): (shown: Shown) -> ()
	return function(shown: Shown)
		local player = shown.player
		local ana = player.world.services.Players.LocalPlayer
		ana:SetAttribute("RodustryName", "Ana")
		local user = Player.create()
		-- As long as Roblox lets a name be.
		user.name = "Dee of the long name"
		user:add()
		user.team = Vars.player.team
		local dee = host.attributed({ UserId = 14, DisplayName = "Dee" })
		dee:SetAttribute("RodustryName", user.name)
		table.insert(player.others, dee)
		shown.frame(3)
		Vars.ui.listfrag:toggle()
		shown.frame(5)
		assert.equal({ under("Ana"), under(user.name) }, { {}, {} })

		local wins = stat(ana, "IntValue", "Wins", 12)
		stat(ana, "StringValue", "Rank", "[Gold]")
		stat(ana, "NumberValue", "K/D", 1.5)
		stat(ana, "IntValue", "Coins", 2500000)
		stat(ana, "IntValue", "Fifth", 5)
		for i = 1, 4 do
			stat(dee, "StringValue", `The longest nam{i}`, "sixteen letters.")
		end
		shown.frame(30)
		local gray = "[#bfbfbf]"
		-- A phone has two beside each other.
		local function lines(all: { string }): { string }
			return if phone then { `{all[1]}   {all[2]}`, `{all[3]}   {all[4]}` } else { table.concat(all, "   ") }
		end
		assert.equal(
			under("Ana"),
			lines({
				`{gray}Wins[] 12`,
				`{gray}Rank[] [[Gold]`,
				`{gray}K/D[] 1.5`,
				`{gray}Coins[] 2.5[gray]{UI.millions}[]`,
			})
		)
		local long = 0
		for _, fault in
			screens.look(Core.scene:find("playerlist"), {
				width = if phone then 667 else 911,
				height = if phone then 375 else 416,
				edges = { 0, 0, 0, 0 },
				fingers = phone,
			})
		do
			-- As long as they can be, they end in "...".
			assert.truthy(string.find(fault, "cut off: stats", 1, true) == 1 and string.find(fault, "longest"), fault)
			long += 1
		end
		assert.equal(long, if phone then 2 else 1)
		for _, name in { "Ana", user.name } do
			local _, of = rows()
			local row, all = of[name], labels(name)
			local names = all[1].parent
			assert.truthy(names.x >= 0 and names.x + names:getWidth() <= row:getWidth() + 0.5)
			assert.truthy(names.y >= -0.5 and names.y + names:getHeight() <= row:getHeight() + 0.5)
			-- Each under the one before, and all within the row.
			local above = names:getChildren():first()
			for _, label in all do
				assert.truthy(label.x + label:getWidth() <= names:getWidth() + 0.5)
				assert.truthy(label.y + label:getHeight() <= above.y + 0.5)
				above = label
			end
			assert.truthy(above.y >= -0.5, `{above.y}`)
		end

		-- Roblox's order goes before their own.
		local priority, primary = host.child("NumberValue"), host.child("BoolValue")
		priority.Name, priority.Value, priority.Parent = "Priority", 3, wins.Parent:FindFirstChild("Fifth")
		primary.Name, primary.Value, primary.Parent = "IsPrimary", true, wins.Parent:FindFirstChild("K/D")
		wins.Value = 13
		shown.frame(30)
		assert.equal(
			under("Ana"),
			lines({ `{gray}K/D[] 1.5`, `{gray}Fifth[] 5`, `{gray}Wins[] 13`, `{gray}Rank[] [[Gold]` })
		)
	end
end

-- Roblox's own list, for a place that wants it.
local function robloxList(phone: boolean): (shown: Shown) -> ()
	return function(shown: Shown)
		local list = Vars.ui.listfrag
		local function enabled(): boolean
			return shown.hidden.PlayerList == false
		end
		assert.equal(enabled(), phone)
		if phone then
			-- It is in Roblox's menu, and the button is still the game's.
			list:toggle()
			assert.equal(list.visible, true)
			return
		end
		list:toggle()
		assert.equal({ list.visible, enabled() }, { false, true })
		list:toggle()
		assert.equal(list.visible, false)
		-- The game's own is in the menu.
		Vars.ui.paused:show()
		shown.frame(30)
		local button = Vars.ui.paused:find("players")
		assert.equal(
			screens.look(Vars.ui.paused, { width = 911, height = 416, edges = { 0, 0, 0, 0 }, fingers = false }),
			{}
		)
		local x, y = visiting.middle(button)
		Core.scene:touchDown(x, y, 0, KeyCode.mouseLeft)
		Core.scene:touchUp(x, y, 0, KeyCode.mouseLeft)
		shown.frame(30)
		assert.equal({ list.visible, Vars.ui.paused:isShown() }, { true, false })
		list:toggle()
		assert.equal(list.visible, false)
	end
end

return keep({ Core, Vars, FileSystem, PlayerListFragment }, {
	["friends are first, each has their picture, and others can be asked, at a computer"] = visiting.playing(
		false,
		false,
		people(false)
	),
	["a line under a name has the values of a place's, at a computer"] = visiting.playing(false, false, values(false)),
	["a line under a name has the values of a place's, on a phone"] = visiting.playing(true, false, values(true)),
	["a place can have Roblox's own list, at a computer"] = visiting.playing(false, true, robloxList(false), nil, true),
	["a place can have Roblox's own list, on a phone"] = visiting.playing(true, true, robloxList(true), nil, true),
	["friends are first, each has their picture, and others can be asked, on a phone"] = visiting.playing(
		true,
		false,
		people(true)
	),
})
