--!strict
-- Rodustry: original file (GPL-3.0).
-- The client of a player who only watches (docs/API.md, "Watching"), and what the others see of them in the list of players.
-- The server says who watches whom (src/net/WatchNews.luau).
--
--   Watching.listen(Vars.netClient)      once for each NetClient
--
-- While this player watches, the camera follows the one they watch, and stays at that player's core while they are dead. A
-- drag or the keys fly it freely, and a press on the world or on the line at the bottom goes back. That line says whom they
-- watch, and has buttons for the one before and the one after, and to leave or to play. The game's own input is locked: there
-- is nothing they can build, set or command. Whatever a changed client sends, the server refuses it.
--
-- All of it is made as a player begins to watch and gone when they end: it costs nobody else anything in a frame. What they
-- ask goes through Vars.net as a packet that is none of upstream's, { call = Watching.CALL, intent = intent }.
local Binding: any = require("../core/input/Binding")
local Core: any = require("../core/arc/Core")
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType")
local Groups: any = require("../core/gen/Groups")
local Icon: any = require("../core/gen/Icon")
local Image: any = require("../core/arc/scene/ui/Image")
local JavaString = require("../core/java/JavaString")
local Num = require("../core/java/Num")
local PlayerListFragment: any = require("../core/ui/fragments/PlayerListFragment")
local Scl: any = require("../core/arc/scene/ui/layout/Scl")
local Strings = require("../core/arc/util/Strings")
local Styles: any = require("../core/ui/Styles")
local Table: any = require("../core/arc/scene/ui/layout/Table")
local Team: any = require("../core/game/Team")
local Tex: any = require("../core/gen/Tex")
local Touchable: any = require("../core/arc/scene/event/Touchable")
local Time = require("../core/arc/util/Time")
local Vars: any = require("../core/Vars")
local WatchNews = require("../net/WatchNews")

local f32 = Num.f32

local Watching = {}

Watching.CALL = "watchIntent"

-- For a host: what it does as this player begins to watch, and as they end.
Watching.began = nil :: (() -> ())?
Watching.ended = nil :: (() -> ())?

-- How far a finger or the mouse goes, in units of the interface, before a press is a drag, and how fast the keys fly the
-- camera, in world units a tick: as DesktopInput's.
local DRAG, SPEED, FAST = 10, 4.5, 15
-- How much of the way to whom they watch the camera goes in a tick: as DesktopInput's.
local PULL = 0.08
-- The line's height, and the width of whom they watch, with a mouse and with fingers: a phone's screen has some 600 units when
-- it is held upright.
local HEIGHT, WIDTH, NARROW = 48, 300, 240

type Me = WatchNews.Me

-- What this player sees now, if they watch, and everyone who does.
local me: Me? = nil
local all: { WatchNews.Watcher } = {}

-- What is written on the keys of a gamepad that do what the line's buttons do, if a host has one.
local keys: { before: string, after: string, last: string }? = nil

-- While they watch: the line, the input whose game is locked, whether the camera flies freely, and the press that is on.
type On = {
	line: any,
	input: any,
	-- what is hidden meanwhile, and what said whether it is there
	hidden: { { element: any, visibility: any } },
	free: boolean,
	pressed: boolean,
	moved: number,
	-- where the pointer was in the last frame
	atX: number,
	atY: number,
	-- what flies it besides the keys: a host's gamepad, -1 to 1 each way
	flyX: number,
	flyY: number,
}
local on: On? = nil
-- Where the camera was in a world that they saw all of, to be there again once they have it from another view.
local last: { map: string, x: number, y: number }? = nil

local function ask(intent: { [string]: any })
	Vars.net:send({ call = Watching.CALL, intent = intent }, true)
end

local function playerOf(id: number?): any?
	return if id ~= nil then Groups.player:getByID(id) else nil
end

--#region the input

local function lock(): boolean
	return on ~= nil
end

-- What the list of players and the map ask of the input, for one whose game is locked.
local function spectate(_input: any, unit: any): boolean
	local user = if unit ~= nil and unit.getPlayer ~= nil then unit:getPlayer() else nil
	if user == nil or me == nil or on == nil or not (me.steps or user.id == me.follows) then
		return false
	end
	on.free = false
	if user.id ~= me.follows then
		ask({ type = "watch", player = user.id })
	end
	return true
end

local function panCamera(_input: any, position: any)
	if on ~= nil then
		on.free = true
		Core.camera.position:set(position)
	end
end

local function showUI(input: any, shown: boolean)
	if input.uiGroup ~= nil then
		input.uiGroup.visibleField = shown
	end
end

-- Has the game's input do nothing. A phone with a keyboard changes from one input to another.
local function take(now: On)
	local input = Vars.control.input
	if rawequal(now.input, input) then
		return
	end
	Watching.release(now)
	now.input = input
	input.inputLocks:add(lock)
	input.spectate, input.panCamera = spectate, panCamera
	input.block, input.spectating = nil, nil
	-- As their unit is gone the input takes the nearest one of its kind, before the server has said whose that is.
	input.controlledType = nil
	if not Vars.player:dead() then
		Vars.player:clearUnit()
	end
	input.selectPlans:clear()
	showUI(input, false)
end

function Watching.release(now: any)
	local input = now.input
	if input ~= nil then
		input.inputLocks:remove(lock)
		input.spectate, input.panCamera = nil, nil
		showUI(input, true)
		now.input = nil
	end
end

--#endregion
--#region the camera

-- Where the camera belongs: at the unit of whom they watch, or at that player's core. Nil if it stays where it is.
local function target(): any?
	local user = if me ~= nil then playerOf(me.follows) else nil
	if user == nil then
		return nil
	elseif not user:dead() then
		return user.unit
	end
	return user:core()
end

local function fly(now: On, x: number, y: number)
	if x ~= 0 or y ~= 0 then
		now.free = true
		local position = Core.camera.position
		position.x, position.y = f32(position.x + x), f32(position.y + y)
	end
end

-- The keys, and what a host has besides.
local function steer(now: On)
	local input, scene = Core.input, Core.scene
	if scene:hasField() or scene:hasDialog() or Vars.ui.chatfrag:shown() then
		return
	end
	local x = input:axis(Binding.moveX) + now.flyX
	local y = input:axis(Binding.moveY) + now.flyY
	local length = math.sqrt(x * x + y * y)
	if length > 0 then
		local speed = (if input:keyDown(Binding.boost) then FAST else SPEED) * Time.delta / math.max(length, 1)
		fly(now, x * speed, y * speed)
	end
end

-- A drag of the world, by one finger or the mouse. With two, it is the zoom's. Where the pointer is says how far it went: the
-- input's deltas are only of its last move, and there can be several in a frame.
local function drag(now: On)
	local input = Core.input
	local x, y = input:mouseX(), input:mouseY()
	local dx, dy = x - now.atX, y - now.atY
	now.atX, now.atY = x, y
	if input:justTouched() and not now.pressed then
		-- Where it is, and not what the scene had under the pointer in its last frame: a finger was nowhere then.
		now.pressed = not Core.scene:hasMouse(x, y) and not Core.scene:hasDialog()
		now.moved = 0
		-- How far it came to get here is no drag.
	elseif not now.pressed then
		return
	elseif input:isTouched(1) then
		now.moved = math.huge
	elseif input:isTouched() then
		now.moved += math.abs(dx) + math.abs(dy)
		if now.moved > Scl.scl(DRAG) then
			local scale = Core.camera.width / Core.graphics:getWidth()
			fly(now, -dx * scale, -dy * scale)
		end
	else
		now.pressed = false
		if now.moved <= Scl.scl(DRAG) then
			now.free = false
		end
	end
end

-- Each frame of the game while they watch. The line can't do it: the interface has a frame when something in it is due (Panes).
local function update(now: On)
	if not Vars.state:isGame() then
		return
	end
	take(now)
	-- A ping of theirs is nobody's.
	Vars.player.pingTime = 0
	drag(now)
	steer(now)
	local camera, world = Core.camera, Vars.world
	local at = if now.free then nil else target()
	if at ~= nil and not Vars.renderer:isCutscene() then
		camera.position:lerpDelta(at, if Core.settings:getBool("smoothcamera") then f32(PULL) else 1)
	elseif now.free then
		camera.position:clamp(0, 0, world:unitWidth(), world:unitHeight())
	end
end

--#endregion
--#region the line at the bottom

local function says(): string
	local seen = me :: Me
	if seen.everything then
		return Vars.state.map:name()
	end
	local user = playerOf(seen.follows)
	return if user ~= nil then user:coloredName() else Core.bundle:get("waiting.players")
end

-- Out of the world, as by the menu.
local function leave()
	Vars.ui.paused:runExitSave()
end

-- What each button does, for a host whose player has none of the keys: a gamepad.
function Watching.step(by: number)
	if me ~= nil and me.steps and on ~= nil then
		on.free = false
		ask({ type = "watch", step = by })
	end
end

function Watching.back()
	if on ~= nil then
		on.free = false
	end
end

function Watching.playOrLeave()
	if me == nil then
		return
	elseif me.canPlay then
		ask({ type = "play" })
	else
		leave()
	end
end

-- Flies the camera, -1 to 1 each way, until it is told another.
function Watching.fly(x: number, y: number)
	if on ~= nil then
		on.flyX, on.flyY = x, y
	end
end

-- One of the two buttons for another player. With a gamepad it says which key does the same.
local function stepper(row: any, icon: any, key: string?, by: number, name: string)
	local function press()
		Watching.step(by)
	end
	local cell = if key ~= nil
		then row:button(key, icon, Styles.cleart, press):width(HEIGHT * 2)
		else row:button(icon, Styles.cleari, press):width(HEIGHT)
	cell:name(name)
end

local function fill(line: any)
	local seen = me :: Me
	line:clear()
	line:table(Styles.black6, function(row: any)
		row.touchableField = Touchable.enabled
		row:defaults():height(HEIGHT)
		if seen.steps then
			stepper(row, Icon.left, if keys ~= nil then keys.before else nil, -1, "watchbefore")
		end
		-- An eye says it in every language, and leaves the room to the name.
		local button = row:button("", Icon.eye, Styles.cleart, Watching.back)
			:width(if Vars.mobile then NARROW else WIDTH)
			:name("watchname")
			:get()
		local label = button:getLabel()
		label:setTextProv(says)
		label:setWrap(false)
		label:setEllipsisBool(true)
		if seen.steps then
			stepper(row, Icon.right, if keys ~= nil then keys.after else nil, 1, "watchafter")
		end
		local does = Core.bundle:get(if seen.canPlay then "play" else "quit")
		row:button(
			if keys ~= nil then `{does} [accent]{keys.last}` else does,
			if seen.canPlay then Icon.play else Icon.exit,
			Styles.cleart,
			Watching.playOrLeave
		)
			:minWidth(110)
			:name("watchend")
			:get()
			:margin(0, 12, 0, 12)
	end)
end

-- keys: nil if this player has no gamepad in their hands.
function Watching.showKeys(now: { before: string, after: string, last: string }?)
	keys = now
	if on ~= nil then
		fill(on.line)
	end
end

--#endregion

local function hide(): boolean
	return false
end

local function stop()
	me = nil
	local now = on
	if now == nil then
		return
	end
	on = nil
	Watching.release(now)
	now.line:remove()
	for _, one in now.hidden do
		one.element.visibility = one.visibility
	end
	local at = Core.camera.position
	last = { map = Vars.state.map:name(), x = at.x, y = at.y }
	if Watching.ended ~= nil then
		Watching.ended()
	end
end

local function start()
	local now: On = {
		line = nil,
		input = nil,
		hidden = {},
		free = false,
		pressed = false,
		moved = 0,
		atX = 0,
		atY = 0,
		flyX = 0,
		flyY = 0,
	}
	on = now
	-- There is nothing for them to build, and no hint is for them.
	for _, element in { Vars.ui.hudfrag.blockfrag.toggler, Vars.ui.hints.group } do
		table.insert(now.hidden, { element = element, visibility = element.visibility })
		element.visibility = hide
	end
	Vars.ui.hudGroup:fill(function(line: any)
		now.line = line
		line.name = "watching"
		line:bottom()
		line:visible(function(): boolean
			return Vars.ui.hudfrag:shown()
		end)
	end)
	take(now)
	local at, position = target(), Core.camera.position
	if at ~= nil then
		-- From another corner of the map it would only be a blur.
		position:set(at)
	elseif last ~= nil and last.map == Vars.state.map:name() then
		position:set(last.x, last.y)
	else
		-- The game goes to the player's own core, and they have none.
		local core = Vars.state.rules.defaultTeam:core()
		if core ~= nil then
			position:set(core)
		else
			position:set(Vars.world:unitWidth() / 2, Vars.world:unitHeight() / 2)
		end
	end
	if Watching.began ~= nil then
		Watching.began()
	end
end

local function hear(contents: string)
	local mine, everyone = WatchNews.read(contents)
	if everyone ~= nil then
		all = everyone
	end
	if mine ~= nil then
		local before = me
		me = mine
		-- Without fog the view goes from one team to another in the same world.
		Vars.player:setTeam(Team.get(mine.team))
		if on == nil then
			start()
		elseif before ~= nil and before.follows ~= mine.follows then
			on.free = false
		end
		fill((on :: On).line)
	end
end

-- What this player sees, or nil if they play.
function Watching.now(): Me?
	return me
end

-- Whether the camera flies freely.
function Watching.isFree(): boolean
	return on ~= nil and on.free
end

function Watching.all(): { WatchNews.Watcher }
	return all
end

--#region the list of players

-- One who watches is no player to the others, and so not to themselves.
local function plays(user: any): boolean
	return me == nil or not user:isLocal()
end

-- A line for each who watches, after the players.
local function list(content: any, search: string, height: number): boolean
	local any = false
	for _, one in all do
		if
			search ~= ""
			and string.find(Strings.stripColors(JavaString.toLowerCase(one.name)), search, 1, true) == nil
		then
			continue
		end
		any = true
		local row = Table.new()
		row:left():margin(5):marginBottom(10):background(Tex.underline)
		row:add(Image.new(Icon.eye)):size(height)
		local whom = playerOf(one.follows)
		row:add(if whom ~= nil then `{one.name}\n[lightgray]> {whom:coloredName()}` else one.name)
			:style(Styles.outlineLabel)
			:growX()
			:wrap(true)
			:pad(10)
		content:add(row):width(if Vars.mobile then 350 else 470):height(height + 14)
		content:row()
	end
	return any
end

--#endregion

-- The last NetClient that was listened to.
local listened: any = nil

function Watching.listen(netClient: any)
	stop()
	all, last, listened = {}, nil, netClient
	PlayerListFragment.plays, PlayerListFragment.others = plays, list
	netClient:addPacketHandler(WatchNews.TYPE, hear)
	Events.run(EventType.Trigger.update, function()
		if on ~= nil and rawequal(listened, netClient) then
			update(on)
		end
	end)
	-- The next world's server says anew who watches it.
	Events.on(EventType.ResetEvent, function()
		stop()
		all = {}
	end)
end

return Watching
