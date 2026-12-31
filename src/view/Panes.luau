--!strict
-- Rodustry: original file (GPL-3.0).
-- The interface in pieces, each of which is acted and drawn when it is due and not in every frame. Upstream's scene acts, lays out
-- and draws all it has in each. But next to nothing on it changes: a clock, a few numbers, a bar. So each fragment of the game's and
-- each dialog is a pane: a draw list of its own, which a host shows apart from the others and keeps on the screen meanwhile.
--
--   panes:next(seconds, ticks)     another frame of the interface's, so long after its last
--   scene.panes = panes            has Scene.act and Scene.draw go by them, in place of the scene's root
--   panes.changed, panes.gone      then: those that show something else than before, and those that aren't in the scene any more
--
-- A pane is a child of the scene's root, or of a group in it that only holds others as large as the scene (UI.hudGroup).
--
-- When one is due:
--   - One whose last drawing differed from the one before has every frame of the interface's, 30 a second at most (SHORT). One that
--     showed the same again waits longer each time, up to LONG in a game: so a number that changes once in a while is that late at most.
--     Its labels that ask for their text (Label.setTextProv) are asked in each frame all the same, and it is due at once when one says
--     something else: a clock, or a name that moves in steps, has each step in its frame.
--   - Those that wait take turns, a few of them in a frame, so that no frame has all of them.
--   - At once: one that is new or was laid out anew (whoever adds something to it does that), that has an action, that the pointer
--     moves over or a finger holds, that is written in or just was, and one with a step in it that a host works on for more than a frame (a
--     chart, a planet). A host may have one of the last kind rest between two frames (rest): a planet that nobody turns, or that another
--     dialog lies over.
--   - A key or a button that went down or up is there for one frame only, and any of them may ask for it. So all are acted then.
--     What that changes is drawn at once where it is laid out anew, shows or hides, or lies under the pointer, the rest in the next frames.
--
-- Each has its own time: Time.delta and the frame's length are what went by since it was acted or drawn last. So what fades, fills or
-- counts takes as long as it does upstream.
--
-- Behind a dialog that a host says is over all else (cover), a pane is acted and drawn twice a second (UNDER), or when it shows or hides: a
-- tenth of its light is seen. If it shows something else then, and not because it moves, it has the next frame too: what an act changes may
-- only be laid out by another. One that comes or goes, as the loading screen does, has every frame until it's done: its actions take turns,
-- and half a second for each would leave it there for long. Another dialog there is acted as ever, and not drawn at all: the host doesn't
-- show it then. A press has all of them acted. Once the dialog is gone, they are due at once. While it fades away they are so by turns, a few a
-- frame (BACK), from the front: each shows meanwhile what it did half a second before at most. The first frame is that of what comes back behind them
-- all, as a game's world, so they wait for the next, and so does the dialog, which has the time of both then.
--
-- A host whose client has too much to do may have those that change little wait longer (longest), and have labels asked less often (tells).
--
-- With KEEPS false every pane has every frame, and the picture is upstream's.
local Blending = require("../core/arc/graphics/Blending") :: any
local Core = require("../core/arc/Core") :: any
local Dialog = require("../core/arc/scene/ui/Dialog") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Dots = require("./Dots")
local DrawList = require("./DrawList") :: any
local Element = require("../core/arc/scene/Element") :: any
local Group = require("../core/arc/scene/Group") :: any
local Marks = require("./Marks")
local Num = require("../core/java/Num")
local Obj = require("../core/java/Obj")
local RepeatAction = require("../core/arc/scene/actions/RepeatAction") :: any
local Slide = require("./Slide")
local Specks = require("./Specks")
local Time = require("../core/arc/util/Time") :: any
local WidgetGroup = require("../core/arc/scene/ui/layout/WidgetGroup") :: any

local f32 = Num.f32
local readu8 = buffer.readu8

local Panes = {}
Panes.__index = Panes

Panes.KEEPS = true
-- Whether the small map's units are one step of its list, which the host shows by a shorter way (Dots).
Panes.DOTS = true
-- Whether the places under attack on a map are one too (Marks).
Panes.MARKS = true
-- Whether what a player drags about as a whole is one, which the host moves (Slide).
Panes.SLIDES = true
-- The same for a list that is scrolled.
Panes.LISTS = true
-- From how many units on it on the small map has one dot for those that lie on each other (Specks), or nil: never. It has one for each again
-- under three quarters of that, and while the panes aren't `eased`.
Panes.SPECKS = nil :: number?

-- In seconds. A dialog is what a player looks at, so it waits no longer than SHORT.
local SHORT, LONG = 1 / 30, 1 / 5
Panes.SHORT, Panes.LONG = SHORT, LONG
-- How long one waits behind a dialog, in seconds.
Panes.UNDER = 1 / 2
-- How much time a dialog that comes or goes has in one frame at most, in seconds: the frame after the one that it was made in is told of all
-- the time that took, and it would be there without having faded in.
Panes.FADES = 1 / 25
-- For how long a dialog has shown the same before it waits longer than SHORT, in seconds.
local STAYS = 1
-- How much sooner one may have its turn, since frames don't come as asked.
local EARLY = 1 / 100
-- How much longer one waits each time that it showed the same.
local GROWS = 2
-- How many of those that only had to wait have a frame, at least.
local MOST = 2

-- How many that were behind a dialog have their turn in each frame as it goes.
local BACK = 3

-- As DrawList has it.
local STRIDE = 92
-- For how many records a list has room at first. Each pane has two, and most of the game's draw a dozen or none.
local ROOM = 16

export type Pane = {
	element: any,
	-- The group that it is in, with the groups that that is in.
	holder: Holder,
	-- Which of them it is, from the back.
	order: number,
	-- What it shows, with all of its records' bytes, and the list that it is drawn into next.
	list: any,
	bytes: string,
	spare: any,
	-- When it was acted and drawn last, by the panes' own clock and in ticks.
	acted: number,
	actedTicks: number,
	drawn: number,
	drawnTicks: number,
	-- The labels in it that asked for their text as it was acted, and whether it is due since one says something else.
	labels: { any },
	told: boolean,
	-- How long it waits, in seconds, and how long at least when nothing has it due at once.
	wait: number,
	least: number,
	-- When it showed something else last.
	since: number,
	-- Whether it was acted and not drawn since, and whether that has to be in this frame.
	owed: boolean,
	now: boolean,
	-- For how long it has been due, in seconds.
	past: number,
	-- Whether it has an action, whether that is its first since it was acted, and whether it has a step that is never done.
	moving: boolean,
	fresh: boolean,
	restless: boolean,
	-- How long it waits though it has such a step, in seconds.
	rest: number,
	-- Whether it was to be laid out, and seen, when it was drawn last.
	unlaid: boolean,
	seen: boolean,
	dialog: boolean,
	-- Whether it is behind the dialog that covers all, and whether it has one more turn there.
	under: boolean,
	again: boolean,
	-- In how many frames it is due after the dialog began to go, or 0. And whether it is a dialog that goes, whose first frame was left out.
	back: number,
	late: boolean,
	-- What a host shows it with. One that is gone has nil once the host has taken it off the screen.
	view: any,
}

-- A group whose children are panes. The first is the scene's root.
type Holder = { group: any, parent: Holder?, seen: boolean }

export type Panes = typeof(setmetatable(
	{} :: {
		-- All of them from the back, and by their element.
		panes: { Pane },
		of: { [any]: Pane },
		holders: { Holder },
		held: { [any]: Holder },
		changed: { Pane },
		gone: { Pane },
		-- How long one waits at most, in seconds: LONG in a game. Elsewhere there is time for more.
		longest: number,
		-- For how long a pane isn't asked again whether a label in it says something else, in seconds, and whether the host has much to do.
		tells: number,
		eased: boolean,
		-- The dialog that all else is behind, or nil, and how long a dialog waits at most that has shown the same for a second (STAYS).
		cover: any,
		-- And the one of the frame before.
		covered: any,
		stands: number,
		-- What the host says of this frame: a key, a button or a finger went down or up, and something moves under the pointer.
		pressed: boolean,
		lively: boolean,
		-- The pane that the pointer was over, and the one that was written in.
		over: Pane?,
		written: Pane?,
		clock: number,
		ticks: number,
		-- How long this frame is, in seconds and in ticks.
		seconds: number,
		passed: number,
		-- Whether the scene was drawn in this frame. If not, nothing of it is to be seen (Vars.disableUI).
		drew: boolean,
		-- The one that is acted now.
		acting: Pane?,
		-- How many of those that only had to wait have this frame.
		most: number,
	},
	Panes
))

function Panes.new(): Panes
	return setmetatable({
		panes = {},
		of = {},
		holders = {},
		held = {},
		changed = {},
		gone = {},
		longest = LONG,
		tells = 0,
		eased = false,
		cover = nil :: any,
		covered = nil :: any,
		stands = SHORT,
		pressed = false,
		lively = false,
		over = nil :: Pane?,
		written = nil :: Pane?,
		clock = 0,
		ticks = 0,
		seconds = 0,
		passed = 0,
		drew = false,
		acting = nil :: Pane?,
		most = MOST,
	}, Panes)
end

-- A pane's list. It notes a step that isn't the same when it looks the same, since what a host makes of it may not be done, and leaves
-- out what is wholly clear: a warning that has faded away still changes its color.
local PaneList: any = setmetatable({}, DrawList)
PaneList.__index = PaneList

local bits = buffer.create(4)
local function clear(color: number): boolean
	buffer.writef32(bits, 0, color)
	return readu8(bits, 3) == 0
end

-- Whether what is clear leaves what is behind it as it is.
local function blends(list: any): boolean
	return list.customShader == nil and (list.blending == Blending.normal or list.blending == Blending.additive)
end

function PaneList.call(self: any, what: any)
	if what.name ~= "dots" and what.name ~= "marks" and what.name ~= "scissor" and what.name ~= "slide" then
		self.restless = true
	elseif self.boxX ~= nil and what.name == "scissor" and what.x ~= nil then
		-- In one that slides: a host counts from the box that it shows.
		what.x -= self.boxX
		what.y -= self.boxY
	end
	DrawList.call(self, what)
end

-- The units of the small map, to be added and then called, or nil to have them drawn one by one. There is one such step in a list.
function PaneList.dots(self: any): Dots.Dots?
	if not Panes.DOTS then
		return nil
	end
	local dots = self.units
	if dots == nil then
		dots = Dots.new()
		self.units = dots
	end
	return dots
end

-- The places under attack on a map, to be added and then called, or nil to have each drawn. reach and stroke: how far their sides are from the middle, and
-- how thick. count: how many there will be. whole: the map is the one over the whole screen, where each can be told from the next.
function PaneList.marks(self: any, reach: number, stroke: number, count: number, whole: boolean): Marks.Marks?
	local scale = self:getTransform().val[1]
	if not Panes.MARKS or scale <= 0 then
		return nil
	end
	local marks = self.marked
	if marks == nil then
		marks = Marks.new()
		self.marked = marks
	end
	marks:begin(reach, stroke, if whole then nil else Marks.sideFor(count) / scale)
	return marks
end

-- The same for a crowd, and from how many units on.
function PaneList.specks(self: any): (Specks.Specks?, number)
	local many = Panes.SPECKS
	if many == nil or not Panes.DOTS or not self.eased then
		return nil, math.huge
	end
	local specks = self.crowd
	if specks == nil then
		specks = Specks.new()
		self.crowd = specks
	end
	return specks, many
end

-- By what is dragged, its Slide.
local slides: { [any]: Slide.Slide } = setmetatable({}, { __mode = "k" }) :: any
local newList: () -> any
local same: (a: any, b: any) -> boolean

-- What a player drags about or scrolls as a whole (Slide), as one step. There is none within another.
function PaneList.slide(
	self: any,
	owner: any,
	x: number,
	y: number,
	run: (left: number, bottom: number, right: number, top: number) -> (),
	window: Slide.Window?
): boolean
	if not Panes.SLIDES or self.boxX ~= nil or (window ~= nil and not Panes.LISTS) then
		return false
	end
	local slide: any = slides[owner]
	if slide == nil then
		slide = Slide.new(newList(), newList(), function(a: any, b: any): boolean
			local bytes = a.records * STRIDE
			return a.records == b.records
				and buffer.readstring(a.data, 0, bytes) == buffer.readstring(b.data, 0, bytes)
				and same(a, b)
		end)
		slides[owner] = slide
	end
	local step = slide:draw(self, x, y, run, window)
	if step == nil then
		return false
	end
	self.restless = self.restless or slide.list.restless
	self:call(step)
	return true
end

-- What moves so, if it was drawn: for the tests.
function Panes.slideOf(owner: any): Slide.Slide?
	return slides[owner]
end

function PaneList.draw(self: any, ...: any)
	if clear(self.colorPacked) and blends(self) then
		return
	end
	DrawList.draw(self, ...)
end

function PaneList.drawVertices(self: any, texture: any, vertices: { number }, offset: number, count: number)
	local size = if count == 20 then 5 else 6
	local seen = not blends(self)
	for at = offset + 3, offset + count, size do
		if seen or not clear(vertices[at]) then
			seen = true
			break
		end
	end
	if seen then
		DrawList.drawVertices(self, texture, vertices, offset, count)
	end
end

function PaneList.begin(self: any)
	DrawList.begin(self)
	if self.units ~= nil then
		self.units:begin()
	end
	if self.crowd ~= nil then
		self.crowd:begin()
	end
end

-- The one of the two that isn't in the list this time holds on to nobody either.
function PaneList.finish(self: any)
	DrawList.finish(self)
	if self.units ~= nil then
		self.units:finish()
	end
	if self.crowd ~= nil then
		self.crowd:finish()
	end
end

function newList(): any
	local list: any = setmetatable(DrawList.new(ROOM), PaneList)
	list.restless, list.eased = false, false
	list:begin()
	return list
end

function Panes.next(self: Panes, seconds: number, ticks: number)
	-- After a frame that failed.
	self.acting = nil
	self.drew = false
	self.clock += seconds
	self.ticks += ticks
	self.seconds, self.passed = seconds, ticks
	table.clear(self.changed)
	-- The scene may be acted between two frames too, as after something was unlocked (ResearchDialog), or a frame fail. So one that is
	-- still on the screen stays here until the host has taken it off.
	local gone = self.gone
	for i = #gone, 1, -1 do
		if gone[i].view == nil then
			table.remove(gone, i)
		end
	end
end

-- Whether a group only holds others, each as large as it is.
local function holds(element: any): boolean
	local class = getmetatable(element)
	return (class == WidgetGroup or class == Group)
		and element.fillParent
		and not element.transform
		and element.cullingArea == nil
		and rawget(element, "act") == nil
		and rawget(element, "draw") == nil
end

-- Looks which panes there are. Nearly always they are those of the last time.
local function collect(self: Panes, root: any)
	local panes, of, held = self.panes, self.of, self.held
	local at = 0
	local function walk(group: any): boolean
		local children = group.children
		local items = children.items
		for i = 1, children.size do
			local element = items[i]
			if held[element] ~= nil and element.parent == group and element.fillParent then
				if not walk(element) then
					return false
				end
			else
				at += 1
				local pane = panes[at]
				if pane == nil or pane.element ~= element or pane.holder.group ~= group then
					return false
				end
			end
		end
		return true
	end
	if held[root] ~= nil and walk(root) and at == #panes then
		return
	end

	local before = table.clone(of)
	table.clear(panes)
	table.clear(of)
	table.clear(self.holders)
	table.clear(held)
	local function gather(group: any, parent: Holder?)
		local holder: Holder = { group = group, parent = parent, seen = true }
		table.insert(self.holders, holder)
		held[group] = holder
		local children = group.children
		for i = 1, children.size do
			local element = children.items[i]
			if holds(element) then
				gather(element, holder)
				continue
			end
			local pane = before[element]
			if pane == nil then
				pane = {
					element = element,
					holder = holder,
					order = 0,
					list = newList(),
					bytes = "",
					spare = newList(),
					acted = self.clock - self.seconds,
					actedTicks = self.ticks - Time.delta,
					drawn = self.clock - self.seconds,
					drawnTicks = self.ticks - Time.delta,
					labels = {},
					told = false,
					wait = 0,
					least = SHORT,
					since = self.clock,
					owed = true,
					now = true,
					past = 0,
					moving = false,
					fresh = false,
					restless = false,
					rest = 0,
					unlaid = false,
					seen = false,
					dialog = Obj.instanceOf(element, Dialog),
					under = false,
					again = false,
					back = 0,
					late = false,
					view = nil,
				}
			else
				before[element] = nil
				pane.holder = holder
				if pane.dialog then
					-- Which dialog is on top shows.
					pane.wait = 0
				end
			end
			table.insert(panes, pane)
			pane.order = #panes
			of[element] = pane
		end
	end
	gather(root, nil)
	-- In the order they stood in: which of them a host's next pane has the sprites of goes by it.
	local gone: { Pane } = {}
	for _, pane in before do
		table.insert(gone, pane)
	end
	table.sort(gone, function(a, b): boolean
		return a.order < b.order
	end)
	for _, pane in gone do
		table.insert(self.gone, pane)
		if self.over == pane then
			self.over = nil
		end
		if self.written == pane then
			self.written = nil
		end
	end
end

-- The pane that an element is in, or nil.
function Panes.find(self: Panes, element: any): Pane?
	local at = element
	while at ~= nil do
		local pane = self.of[at]
		if pane ~= nil then
			return pane
		end
		at = at.parent
	end
	return nil
end

-- Has the pane that an element is in due at once (Element.addAction).
function Panes.stir(self: Panes, element: any)
	local pane = self:find(element)
	if pane ~= nil then
		if not pane.moving then
			pane.moving, pane.fresh = true, true
		end
	end
end

-- Has the pane that an element is in wait no longer than so many seconds.
function Panes.hurry(self: Panes, element: any, seconds: number)
	local pane = self:find(element)
	if pane ~= nil then
		pane.wait = math.min(pane.wait, seconds)
	end
end

-- Has the pane that an element is in wait so many seconds even if it changes each time. For one whose changes are too small to be
-- seen one by one.
function Panes.slow(self: Panes, element: any, seconds: number)
	local pane = self:find(element)
	if pane ~= nil then
		pane.least = seconds
	end
end

-- Has the pane that an element is in wait so many seconds though it has a step that is never done. What it does by itself, as fading away,
-- and what a player does to it have it due as ever, but for the pointer over it, which has 30 frames a second then.
function Panes.rest(self: Panes, element: any, seconds: number)
	local pane = self:find(element)
	if pane ~= nil then
		pane.rest = seconds
	end
end

-- Whether one with a step that is never done is due by that alone.
local function rested(self: Panes, pane: Pane, seconds: number): boolean
	return pane.rest <= 0 or self.clock - pane.acted + math.min(self.seconds / 2, EARLY) >= seconds
end

-- Notes a label that has asked for its text, by textProv, as it was acted (Label.setTextProv).
function Panes.reads(self: Panes, label: any)
	local pane = self.acting
	if pane ~= nil and not pane.dialog then
		table.insert(pane.labels, label)
	end
end

-- Asks the labels of a pane that isn't due whether they say something else.
local function ask(pane: Pane)
	for _, label in pane.labels do
		if label.stage ~= nil then
			local before = label.text
			-- What it asks about may be gone, which whatever hides it finds out as the pane is acted.
			local ok, text = pcall(label.textProv)
			if ok then
				label:setText(text)
			end
			if not ok or label.text ~= before then
				pane.now, pane.told = true, ok
				return
			end
		end
	end
end

-- Whether an element or one in it has an action.
local function acting(element: any): boolean
	if not element.visibleField then
		return false
	elseif element.actionsField.size > 0 then
		return true
	end
	local children = element.children
	if children ~= nil then
		for i = 1, children.size do
			if acting(children.items[i]) then
				return true
			end
		end
	end
	return false
end

-- Whether something that was put into a group since the panes were acted has an action. Nothing told them of it.
local function newcomer(self: Panes, group: any): boolean
	local children = group.children
	for i = 1, children.size do
		local element = children.items[i]
		if self.held[element] ~= nil then
			if element.visibleField and newcomer(self, element) then
				return true
			end
		elseif self.of[element] == nil and acting(element) then
			return true
		end
	end
	return false
end

-- Whether something in one of them has an action: then there is a frame to be made of it. root: the scene's, for what is in it but
-- isn't a pane yet.
function Panes.moves(self: Panes, root: any?): boolean
	for _, pane in self.panes do
		if pane.moving and not pane.under and pane.element.visibleField and pane.holder.seen then
			return true
		end
	end
	return root ~= nil and root.visibleField and newcomer(self, root)
end

-- Whether one that is seen has a step that is never done, as a planet that turns.
function Panes.works(self: Panes): boolean
	for _, pane in self.panes do
		if pane.restless and pane.seen and not pane.under then
			return true
		end
	end
	return false
end

-- Lets go of what was drawn before, as the images of a world that is left: a list keeps what it had until something else is in its
-- place, and one that is hidden isn't drawn into again.
function Panes.release(self: Panes)
	for _, pane in self.panes do
		pane.spare = newList()
		table.clear(pane.labels)
		if not pane.seen then
			pane.list, pane.bytes = newList(), ""
		end
	end
	table.clear(self.gone)
end

-- Forgets what they show, as when the screen has another size: all are drawn and shown.
function Panes.forget(self: Panes)
	for _, pane in self.panes do
		pane.bytes, pane.wait, pane.owed, pane.now = "", 0, true, true
		pane.list.count = -1
	end
end

-- Whether an element is moved, faded or taken away by an action of its own that comes to an end.
local function passes(element: any): boolean
	local actions = element.actionsField
	for i = 1, actions.size do
		local action = actions.items[i]
		if not Obj.instanceOf(action, RepeatAction) or action.repeatCount ~= RepeatAction.FOREVER then
			return true
		end
	end
	return false
end

-- What Scene.act does for the root and all that is in it. delta: in seconds.
function Panes.act(self: Panes, root: any, delta: number)
	local current = self.acting
	if current ~= nil then
		-- One of them has the scene act once more, to be laid out again (PlayerListFragment). Only it needs that.
		current.element:updateVisibility()
		if current.element.visibleField then
			current.element:act(delta)
		end
		return
	end
	collect(self, root)
	local scene, graphics = root.stage, Core.graphics :: any
	local seconds, ticks = graphics.deltaTime, Time.delta
	local clock, tickClock, late = self.clock, self.ticks, math.min(self.seconds / 2, EARLY)
	local every = not Panes.KEEPS
	-- LONG or less has all of them come round as they always did.
	local longest, tells = math.max(self.longest, LONG), self.tells

	for _, holder in self.holders do
		local group = holder.group
		if holder.parent ~= nil then
			group:updateVisibility()
		end
		holder.seen = group.visibleField and (holder.parent == nil or holder.parent.seen)
		if holder.seen then
			Element.act(group, seconds)
		end
	end

	-- What the player has hold of. What isn't in a group may follow the pointer, as a tooltip does.
	local over = self:find(scene.mouseOverElement)
	local focus = scene.keyboardFocus
	if self.lively or self.over ~= over then
		for _, pane in { self.over or false, over or false } :: { any } do
			if pane and (not pane.restless or rested(self, pane, SHORT)) then
				pane.now = true
			end
		end
	end
	self.over = over
	local touches = scene.touchFocuses
	for i = 1, touches.size do
		local pane = self:find(touches.items[i].listenerActor)
		if pane ~= nil then
			pane.now = true
		end
	end
	local writes = if focus ~= nil and not Obj.instanceOf(focus, Dialog) then self:find(focus) else nil
	for _, pane in { self.written or false, writes or false } :: { any } do
		-- The map over the whole screen has the keyboard too, and is one that a host slows down.
		if pane and pane.least <= SHORT then
			pane.now = true
		end
	end
	self.written = writes

	-- Those that only had to wait: the ones that did for longest have their turn, as many as it takes for all to have one in that time.
	local seen = 0
	local cover = if every or self.cover == nil then nil else self.of[self.cover]
	local front = if cover ~= nil then cover.order else 0
	local covered = self.covered
	self.covered = self.cover
	local fades = cover == nil and covered ~= nil and covered.visibleField and passes(covered)
	local going = if fades and not self.pressed then self.of[covered] else nil
	local turns = 0
	for n = #self.panes, 1, -1 do
		local pane = self.panes[n]
		local under = pane.order < front
		if under == pane.under then
			continue
		end
		pane.under, pane.back = under, 0
		if fades and pane.seen and pane.element ~= covered and not acting(pane.element) then
			turns += 1
			pane.back = math.ceil(turns / BACK) + 1
		else
			pane.now = pane.now or not under
		end
	end
	for _, pane in self.panes do
		local under = pane.under
		if pane.back > 0 then
			pane.back = if self.pressed then 0 else pane.back - 1
			if pane.back > 0 and pane.element.visibleField == pane.seen and not passes(pane.element) then
				pane.past = -math.huge
				continue
			end
			pane.back, pane.now = 0, true
		end
		if under and not pane.dialog then
			pane.past = -math.huge
			if
				pane.again
				or clock - pane.acted + late >= Panes.UNDER
				or pane.element.visibleField ~= pane.seen
				or passes(pane.element)
			then
				pane.now = true
			end
			continue
		end
		if
			every
			or pane.moving
			or (pane.restless and rested(self, pane, pane.rest))
			or (pane.wait <= 0 and not (pane.restless and pane.rest > 0))
			or (pane.element.needsLayoutField and not pane.unlaid)
			or (self.lively and pane.holder.parent == nil)
			or pane.element.visibleField ~= pane.seen
		then
			pane.now = true
		end
		if pane.seen and pane.holder.seen then
			seen += 1
			pane.past = clock - pane.acted - math.min(pane.wait, longest)
			if pane.restless and pane.rest > 0 then
				-- It has had its turn, or waits for it.
				pane.past = -math.huge
			end
			if pane.wait <= SHORT and pane.least <= SHORT and pane.past + late >= 0 then
				pane.now = true
			end
		else
			pane.past = -math.huge
		end
	end
	self.most = math.max(MOST, math.ceil(seen * self.seconds / longest - 0.01))
	for _ = 1, if self.pressed then 0 else self.most do
		local first: Pane? = nil
		for _, pane in self.panes do
			if not pane.now and pane.past + late >= 0 and (first == nil or pane.past > first.past) then
				first = pane
			end
		end
		if first == nil then
			break
		end
		first.now = true
	end
	if going ~= nil and going.now then
		going.now, going.late = false, true
		if going.fresh then
			going.fresh, going.acted, going.actedTicks = false, clock - seconds, tickClock - ticks
		end
	end

	for _, pane in self.panes do
		if not pane.holder.seen then
			pane.acted, pane.actedTicks = clock, tickClock
			pane.owed = pane.owed or pane.seen
			pane.now = pane.now or pane.seen
			continue
		end
		if
			not pane.now
			and not self.pressed
			and pane.seen
			and not pane.under
			and pane.back <= 0
			and clock - pane.acted + self.seconds / 2 >= tells
		then
			ask(pane)
		end
		-- One that isn't seen only has to be asked whether it is.
		local due = pane.now or self.pressed or not pane.seen
		if not due then
			continue
		end
		local element = pane.element
		-- An action doesn't have the time from before it was there.
		graphics.deltaTime = if pane.fresh then seconds else clock - pane.acted
		if pane.dialog and element.actionsField.size > 0 then
			graphics.deltaTime = math.min(graphics.deltaTime, if pane.late then Panes.FADES * 2 else Panes.FADES)
		end
		pane.late = false
		Time.delta = tickClock - pane.actedTicks
		pane.fresh = false
		pane.acted, pane.actedTicks = clock, tickClock
		element:updateVisibility()
		pane.moving = false
		table.clear(pane.labels)
		if element.visibleField then
			scene.acted = false
			self.acting = pane
			element:act(graphics.deltaTime)
			self.acting = nil
			pane.moving = pane.moving or scene.acted
			pane.owed = true
			pane.now = pane.now or not pane.seen
		elseif pane.seen then
			pane.owed, pane.now = true, true
		else
			pane.owed, pane.now = false, false
		end
	end
	graphics.deltaTime, Time.delta = seconds, ticks
end

local function sameMatrix(a: any, b: any): boolean
	for i = 1, 9 do
		if a.val[i] ~= b.val[i] then
			return false
		end
	end
	return true
end

-- Whether two lists whose records have the same bytes show the same.
function same(a: any, b: any): boolean
	if a.count ~= b.count or a.looked or b.looked then
		return false
	end
	local orders, sources, images, shaders, blendings = a.order, a.sources, a.images, a.shaders, a.blendings
	local orders2, sources2, images2, shaders2, blendings2 = b.order, b.sources, b.images, b.shaders, b.blendings
	for i = 1, a.count do
		if orders[i] ~= orders2[i] then
			return false
		end
	end
	for r = 1, a.records do
		if shaders[r] ~= shaders2[r] or blendings[r] ~= blendings2[r] then
			return false
		end
		local source, other = sources[r], sources2[r]
		local kind = readu8(a.data, (r - 1) * STRIDE)
		if kind == DrawList.SPRITE or kind == DrawList.QUAD then
			if source ~= other or images[r] ~= images2[r] then
				return false
			end
		elseif kind == DrawList.PROJECTION or kind == DrawList.TRANSFORM then
			if not sameMatrix(source, other) then
				return false
			end
		elseif
			kind == DrawList.CALL
			and (source.name == "dots" or source.name == "marks")
			and other.name == source.name
		then
			if not source:same(other) then
				return false
			end
		elseif kind == DrawList.CALL and source.name == "slide" and other.name == "slide" then
			if not Slide.sameStep(source, other) then
				return false
			end
		elseif kind == DrawList.CALL then
			if
				source.name ~= "scissor"
				or other.name ~= "scissor"
				or source.x ~= other.x
				or source.y ~= other.y
				or source.width ~= other.width
				or source.height ~= other.height
			then
				return false
			end
		elseif source ~= other then
			return false
		end
	end
	return true
end

-- Draws an element as its parents would, one after the other (Group.drawChildren).
local function drawIn(holder: Holder, element: any)
	local group = holder.group
	local parent = holder.parent
	local x, y = group.x, group.y
	if parent ~= nil then
		local at: Holder? = parent
		while at ~= nil do
			local by = at.group
			x = f32(f32(x + by.x) + group.translation.x)
			y = f32(f32(y + by.y) + group.translation.y)
			group, at = by, at.parent
		end
	end
	local cx, cy = element.x, element.y
	element.parentAlpha = holder.group.parentAlpha
	element.x = f32(f32(cx + x) + element.translation.x)
	element.y = f32(f32(cy + y) + element.translation.y)
	-- While its children are drawn, a group is at 0.
	local groups: { any } = {}
	local at: Holder? = holder
	while at ~= nil do
		table.insert(groups, { at.group, at.group.x, at.group.y })
		at.group.x, at.group.y = 0, 0
		at = at.parent
	end
	element:draw()
	for _, one in groups do
		one[1].x, one[1].y = one[2], one[3]
	end
	element.x, element.y = cx, cy
end

local function drawPane(self: Panes, pane: Pane, camera: any)
	local graphics = Core.graphics :: any
	if pane.seen then
		graphics.deltaTime, Time.delta = self.clock - pane.drawn, self.ticks - pane.drawnTicks
	else
		-- While it is hidden no time goes by for it.
		graphics.deltaTime, Time.delta = self.seconds, self.passed
	end
	pane.drawn, pane.drawnTicks = self.clock, self.ticks
	local told = pane.told
	pane.owed, pane.now, pane.told = false, false, false
	local element, list = pane.element, pane.spare
	-- What a record doesn't use is compared too.
	buffer.fill(list.data, 0, 0, math.min(buffer.len(list.data), list.records * STRIDE))
	list:begin()
	list.restless, list.eased = false, self.eased
	Core.batch = list
	pane.seen = element.visibleField and pane.holder.seen
	if pane.seen then
		Draw.reset()
		Draw.proj(camera)
		drawIn(pane.holder, element)
		Draw.flush()
	end
	list:finish()
	pane.unlaid = element.needsLayoutField
	pane.restless = list.restless

	local bytes = buffer.readstring(list.data, 0, list.records * STRIDE)
	if not pane.restless and bytes == pane.bytes and same(list, pane.list) then
		pane.wait = if pane.dialog
			then if self.clock - pane.since < STAYS
				then SHORT
				else math.min(self.stands, math.max(SHORT, pane.wait * GROWS))
			else math.max(pane.least, math.min(self.longest, math.max(SHORT, pane.wait) * GROWS))
		pane.again = false
		return
	end
	-- A text by itself doesn't say that more is to come.
	pane.wait = if pane.dialog then 0 elseif told then pane.wait else pane.least
	pane.since = self.clock
	pane.again = not pane.again and not pane.moving
	pane.list, pane.spare, pane.bytes = list, pane.list, bytes
	table.insert(self.changed, pane)
end

-- What Scene.draw does for the root and all that is in it. Core.batch is what it was afterwards.
function Panes.draw(self: Panes, root: any, camera: any)
	self.drew = true
	-- What was added as they were acted is drawn in the same frame.
	collect(self, root)
	local batch, graphics = Core.batch, Core.graphics :: any
	local seconds, ticks = graphics.deltaTime, Time.delta
	for _, holder in self.holders do
		local group, parent = holder.group, holder.parent
		if parent ~= nil then
			group.parentAlpha = parent.group.parentAlpha
			if group.visibleField then
				group:validate()
			end
		end
		group.parentAlpha = f32(group.parentAlpha * group.color.a)
	end
	local left = self.most
	for _, pane in self.panes do
		if not pane.owed then
			continue
		end
		local element = pane.element
		if pane.under and (pane.dialog or not pane.now) and element.visibleField and pane.seen then
			-- A dialog has what it shows until it is seen again.
			pane.now = false
			if pane.dialog then
				pane.wait = self.stands
			end
			continue
		end
		if
			not pane.now
			and Panes.KEEPS
			and not pane.moving
			and (element.visibleField and pane.holder.seen) == pane.seen
			and not (element.needsLayoutField and not pane.unlaid)
		then
			if left == 0 then
				continue
			end
			left -= 1
		end
		drawPane(self, pane, camera)
	end
	graphics.deltaTime, Time.delta = seconds, ticks
	Core.batch = batch
end

return Panes
