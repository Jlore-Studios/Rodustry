--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/PlayerListFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the dialogs its buttons show are looked up on the click; a host can say how a player's name is shown (nameOf) and give a title behind it (titleOf), have others in the list than those who play (plays, others) and a button for invites (invites), know of a player whether they are a friend, how they look and how to ask them to be one (knownOf), give lines to show under a name (statsOf) and show another list in place of this one (instead); the list stays as it is while a button of it is pressed.

local BaseDialog = require("../dialogs/BaseDialog")
local Call = require("../../gen/Call")
local ClickListener = require("../../arc/scene/event/ClickListener") :: any
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local Groups = require("../../gen/Groups") :: any
local HandCursorListener = require("../../arc/scene/event/HandCursorListener") :: any
local Icon = require("../../gen/Icon") :: any
local Image = require("../../arc/scene/ui/Image") :: any
local ImageButton = require("../../arc/scene/ui/ImageButton") :: any
local Interval = require("../../arc/util/Interval")
local JavaString = require("../../java/JavaString")
local Lines = require("../../arc/graphics/g2d/Lines")
local Num = require("../../java/Num")
local Packets = require("../../net/Packets")
local Pal = require("../../graphics/Pal")
local Scaling = require("../../arc/util/Scaling")
local Label = require("../../arc/scene/ui/Label") :: any
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles") :: any
local Table = require("../../arc/scene/ui/layout/Table") :: any
local Team = require("../../game/Team")
local Tex = require("../../gen/Tex") :: any
local Touchable = require("../../arc/scene/event/Touchable")
local Vars = require("../../Vars") :: any

local AdminAction = Packets.AdminAction

local PlayerListFragment = {}
PlayerListFragment.__index = PlayerListFragment

export type PlayerListFragment = any

-- The port's own: a host can give a player's name in markup of its own, as a function that is asked in each frame, or nil for
-- one that is shown as upstream has it.
PlayerListFragment.nameOf = nil :: ((user: any) -> (() -> string)?)?

-- And a title in markup, or nil for none.
PlayerListFragment.titleOf = nil :: ((user: any) -> string?)?

-- And what a button for inviting friends does, or nil while there is none. It is a client's, in the place of the two that only a
-- server can press.
PlayerListFragment.invites = nil :: (() -> (() -> ())?)?

-- And whether somebody belongs in the list, who may only watch.
PlayerListFragment.plays = nil :: ((user: any) -> boolean)?

-- What a host has in the list after the players, that has this text in it (none is ""): adds its rows, as high as theirs, and
-- returns whether there are any.
PlayerListFragment.others = nil :: ((content: any, search: string, height: number) -> boolean)?

-- And what the host knows of who plays, or nil: friends come first in the list and have a mark, a picture is shown with the unit's
-- icon in its corner, and befriend is what a button does that asks them to be a friend.
export type Known = {
	friend: boolean,
	picture: any?,
	befriend: (() -> ())?,
}
PlayerListFragment.knownOf = nil :: ((user: any) -> Known?)?

-- And one or two lines in markup under a name, or nil for none.
PlayerListFragment.statsOf = nil :: ((user: any) -> { string }?)?

-- And another list in place of this one, as it is to be shown: whether that is there now.
PlayerListFragment.instead = nil :: (() -> boolean)?

-- Draws a title behind a name, if the name has one line and there is room left in it. The rest of the list lies as without it.
local function drawBehind(name: any, text: string)
	local title: any = Label.new(text, Styles.outlineLabel)
	function name.draw(this: any)
		Label.draw(this)
		local at = this:getGlyphLayout().width + Scl.scl(8)
		local width = title:getPrefWidth()
		if at + width <= this.width and this:getPrefHeight() <= title:getPrefHeight() then
			title:setBounds(this.x + at, this.y, width, this.height)
			title.parentAlpha = this.parentAlpha
			title:draw()
		end
	end
end

-- Whether a button of the list is being pressed. A press that lasts until the list is made anew would come to nothing, as it does
-- upstream: a finger's often does.
local function pressed(content: any): boolean
	local focuses = Core.scene.touchFocuses
	for i = 1, focuses.size do
		if focuses.items[i].listenerActor:isDescendantOf(content) then
			return true
		end
	end
	return false
end

function PlayerListFragment.new(): PlayerListFragment
	return setmetatable({
		content = Table.new():marginRight(13):marginLeft(13),
		-- Private.
		visible = false,
		timer = Interval.new(),
		search = nil,
		-- The table of the buttons at the bottom, and what the one for inviting does.
		menu = nil,
		invite = nil,
		players = Seq.new(),
	}, PlayerListFragment)
end

function PlayerListFragment.build(self: PlayerListFragment, parent: any)
	local content, net = self.content, Vars.net
	content.name = "players"
	parent:fill(function(cont: any)
		cont.name = "playerlist"
		cont:visible(function(): boolean
			return self.visible
		end)
		cont:update(function()
			if not (net:active() and Vars.state:isGame()) then
				self.visible = false
				return
			end

			if self.visible and not pressed(content) and self.timer:get(20) then
				self:rebuild()
				content:pack()
				content:act(Core.graphics:getDeltaTime())
				--hacky
				Core.scene:act(0)
			end
		end)

		cont:table(Tex.buttonTrans, function(pane: any)
			pane:label(function(): string
				local size, plays = Groups.player:size(), PlayerListFragment.plays
				if plays ~= nil then
					size = Groups.player:count(plays)
				end
				return Core.bundle:format(if size == 1 then "players.single" else "players", { size })
			end)
			pane:row()

			local search = pane:field(nil, function(_text: string)
				self:rebuild()
			end)
				:grow()
				:pad(8)
				:name("search")
				:maxTextLength(Vars.maxNameLength)
				:get()
			self.search = search
			search:setMessageText(Core.bundle:get("players.search"))

			pane:row()
			pane:pane(content):grow():scrollX(false)
			pane:row()

			pane:tableCons(function(menu: any)
				menu:defaults():growX():height(50):fillY()
				menu.name = "menu"

				self.menu = menu
				self:rebuildMenu()
			end)
				:margin(0)
				:pad(10)
				:growX()
		end)
			:touchable(Touchable.enabled)
			:margin(14)
			:minWidth(360)
	end)

	self:rebuild()
end

function PlayerListFragment.rebuildMenu(self: PlayerListFragment)
	local menu, invites = self.menu, PlayerListFragment.invites
	local invite = if invites ~= nil and Vars.net:client() then invites() else nil
	if self.invite == invite and menu:getChildren().size > 0 then
		return
	end
	self.invite = invite
	menu:clearChildren()
	if invite ~= nil then
		menu:button("@invitefriends", invite):name("invite")
	else
		local function client(_b: any): boolean
			return Vars.net:client()
		end
		menu:button("@server.bans", function()
			Vars.ui.bans:show()
		end):disabledBoolf(client)
		menu:button("@server.admins", function()
			Vars.ui.admins:show()
		end):disabledBoolf(client)
	end
	menu:button("@close", function()
		self:toggle()
	end)
end

-- What can be done to a player.
local function showActions(user: any, allowTeamSwitch: boolean)
	local ui, bundle = Vars.ui, Core.bundle
	local dialog: any = BaseDialog.new(user:coloredName())

	dialog.title:setColor(Color.white)
	dialog.titleTable:remove()

	dialog:closeOnBack()

	local bstyle = Styles.defaultt

	dialog.cont:add(user:coloredName()):row()
	dialog.cont:image(Tex.whiteui, Pal.accent):fillX():height(3):pad(4):row()

	dialog.cont
		:paneCons(function(t: any)
			t:defaults():size(220, 55):pad(3)

			if user ~= Vars.player then
				t:button("@player.ban", Icon.hammer, bstyle, function()
					ui:showConfirm("@confirm", bundle:format("confirmban", { user.name }), function()
						Call.adminRequest(user, AdminAction.ban, nil)
					end)
					dialog:hide()
				end):row()

				t:button("@player.kick", Icon.cancel, bstyle, function()
					ui:showConfirm("@confirm", bundle:format("confirmkick", { user.name }), function()
						Call.adminRequest(user, AdminAction.kick, nil)
					end)
					dialog:hide()
				end):row()

				t:button("@player.trace", Icon.zoom, bstyle, function()
					Call.adminRequest(user, AdminAction.trace, nil)
					dialog:hide()
				end):row()
			end

			--there's generally no reason to team switch outside PvP or sandbox, and it's basically an easy way to cheat
			if allowTeamSwitch then
				t:button("@player.team", Icon.redo, bstyle, function()
					local teamSelect: any = BaseDialog.new(`{bundle:get("player.team")}: {user.name}`)
					teamSelect:setFillParent(false)

					for i, team in Team.baseTeams do
						local b = ImageButton.new(Tex.whiteui, Styles.clearNoneTogglei)
						b:margin(4)
						b:getImageCell():grow()
						b:getStyle().imageUpColor = team.color
						b:clicked(function()
							Call.adminRequest(user, AdminAction.switchTeam, team)
							teamSelect:hide()
						end)
						teamSelect.cont:add(b):size(50):checkedBoolf(function(): boolean
							return user.team == team
						end)

						if i % 3 == 0 then
							teamSelect.cont:row()
						end
					end

					teamSelect:addCloseButton()
					teamSelect:show()

					dialog:hide()
				end):row()
			end

			if not Vars.net:client() and not user:isLocal() then
				t:button("@player.admin", Icon.admin, Styles.togglet, function()
					dialog:hide()
					local id = user:uuid()
					local admins = Vars.netServer.admins

					if user.admin then
						ui:showConfirm("@confirm", bundle:format("confirmunadmin", { user.name }), function()
							admins:unAdminPlayer(id)
							user.admin = false
						end)
					else
						ui:showConfirm("@confirm", bundle:format("confirmadmin", { user.name }), function()
							admins:adminPlayer(id, user:usid())
							user.admin = true
						end)
					end
				end)
					:checkedBoolf(function(): boolean
						return user.admin
					end)
					:row()
			end
		end)
		:row()

	dialog.cont
		:button("@back", Icon.left, function()
			dialog:hide()
		end)
		:padTop(-1)
		:size(220, 55)

	dialog:show()
end

-- s.toUpperCase() of a color's hexadecimal digits is string.upper's.
function PlayerListFragment.rebuild(self: PlayerListFragment)
	local state, net, player, bundle = Vars.state, Vars.net, Vars.player, Core.bundle
	local content, search, players = self.content, self.search, self.players
	local allowTeamSwitch = not state:isCampaign() and (state.rules.pvp or state.rules.infiniteResources)

	content:clear()

	local h = 50
	local found = false

	players:clear()
	Groups.player:copy(players)
	if PlayerListFragment.plays ~= nil then
		players:retainAll(PlayerListFragment.plays)
	end

	local knownOf = PlayerListFragment.knownOf
	local known: { [any]: Known } = {}
	if knownOf ~= nil then
		for _, user in players:toArray() do
			known[user] = knownOf(user) :: any
		end
	end

	local byTeam = Structs.comps(
		Structs.comparing(function(p: any): any
			return p.team
		end),
		Structs.comparingBool(function(p: any): boolean
			return not p.admin
		end)
	)
	players:sort(if next(known) == nil
		then byTeam
		else Structs.comps(
			Structs.comparingBool(function(p: any): boolean
				return not (known[p] ~= nil and known[p].friend)
			end),
			byTeam
		))
	if search:getText() ~= "" then
		players:retainAll(function(p: any): boolean
			local name = Strings.stripColors(JavaString.toLowerCase(p.name))
			return string.find(name, JavaString.toLowerCase(search:getText()), 1, true) ~= nil
		end)
	end

	for _, user in players:toArray() do
		found = true

		if user.con == nil and net:server() and not user:isLocal() then
			return
		end

		local button = Table.new()
		button:left()
		button:margin(5):marginBottom(10)

		local listener = ClickListener.new()

		local iconTable = Table.new()
		function iconTable.draw(this: any)
			Table.draw(this)
			Draw.colorMul(user.team.color, if listener:isOver() then Num.f32(1.3) else 1)
			Draw.alpha(this.parentAlpha)
			Lines.stroke(Scl.scl(4))
			Lines.rect(this.x, this.y, this.width, this.height)
			Draw.reset()
		end

		local clickable = not (state.rules.fog and state.rules.pvp and user.team ~= player.team)

		if clickable then
			iconTable:addListener(listener)
			iconTable:addListener(HandCursorListener.new())
		end
		iconTable:margin(8)
		local icon = Image.new(user:icon()):setScaling(Scaling.bounded)
		local person = known[user]
		if person ~= nil and person.picture ~= nil then
			local corner = Table.new()
			corner:bottom():right():add(icon):size(20)
			iconTable:margin(4)
			iconTable:stack({ Image.new(person.picture), corner }):grow()
		else
			iconTable:add(icon):grow()
		end
		iconTable.name = user.name
		iconTable.touchableField = Touchable.enabled

		iconTable:tapped(function()
			if not user:dead() and clickable then
				-- Ours: false if they can't, for one who only watches (view/Watching).
				if Vars.control.input:spectate(user.unit) ~= false then
					Vars.ui:showInfoFade(bundle:format("viewplayer", { user.name }), 1)
				end
			end
		end)

		button:add(iconTable):size(h)
		local nameOf = PlayerListFragment.nameOf
		local named = if nameOf ~= nil then nameOf(user) else nil
		local statsOf = PlayerListFragment.statsOf
		local stats = if statsOf ~= nil then statsOf(user) else nil
		local names = button
		if stats ~= nil then
			names = Table.new()
			button:add(names):growX():minWidth(0):pad(0, 10, 0, 10)
		end
		local cell = if named ~= nil
			then names:label(named)
			else names:add(`[#{string.upper(user.color:toString())}]{user.name}`)
		cell:style(Styles.outlineLabel):growX()
		if stats ~= nil then
			cell:minWidth(0):ellipsis(true)
			for _, line in stats do
				names:row()
				names
					:add(line)
					:name("stats")
					:style(Styles.outlineLabel)
					:fontScale(0.75)
					:growX()
					:minWidth(0)
					:ellipsis(true)
			end
		else
			cell:wrap(true):pad(10)
		end
		local titleOf = PlayerListFragment.titleOf
		local title = if titleOf ~= nil then titleOf(user) else nil
		if title ~= nil then
			drawBehind(cell:get(), title)
		end

		button:background(Tex.underline)

		button
			:image(Icon.admin)
			:visibleBoolp(function(): boolean
				return user.admin and not (not user:isLocal() and net:server())
			end)
			:padRight(5)
			:get()
			:updateVisibility()

		if person ~= nil and person.friend then
			button:image(Icon.players, Pal.accent):name("friend"):size(h)
		end

		local ustyle = ImageButton.ImageButtonStyle.new()
		ustyle.down = Styles.none
		ustyle.up = Styles.none
		ustyle.imageDownColor = Pal.accent
		ustyle.imageUpColor = Color.white
		ustyle.imageOverColor = Color.lightGray

		if person ~= nil and person.befriend ~= nil then
			button:button(Icon.add, ustyle, person.befriend):name("befriend"):size(h)
		end

		if net:server() or (player.admin and (not user.admin or user == player)) then
			button:add():growY()

			if allowTeamSwitch or user ~= player then
				button
					:button(Icon.menu, ustyle, function()
						showActions(user, allowTeamSwitch)
					end)
					:size(h)
			end
		elseif
			not user:isLocal()
			and not user.admin
			and net:client()
			and Groups.player:size() >= 3
			and player.team == user.team
		then --votekick
			button:add():growY()

			button
				:button(Icon.hammer, ustyle, function()
					Vars.ui:showTextInput(
						"@votekick.reason",
						bundle:format("votekick.reason.message", { user.name }),
						"",
						function(reason: string)
							Call.sendChatMessage(`/votekick #{user.id} {reason}`)
						end
					)
				end)
				:size(h)
		end

		content:add(button):width(if Vars.mobile then 350 else 470):height(h + 14)
		content:row()
	end

	local others = PlayerListFragment.others
	if others ~= nil then
		found = others(content, JavaString.toLowerCase(search:getText()), h) or found
	end

	if not found then
		content:add(bundle:format("players.notfound", {})):padBottom(6):width(350):maxHeight(h + 14)
	end

	content:marginBottom(5)
end

function PlayerListFragment.toggle(self: PlayerListFragment)
	local instead = PlayerListFragment.instead
	if not self.visible and instead ~= nil and instead() then
		return
	end
	self.visible = not self.visible
	if self.visible then
		self:rebuildMenu()
		self:rebuild()
	else
		Core.scene:setKeyboardFocus(nil)
		self.search:clearText()
	end
end

return PlayerListFragment
