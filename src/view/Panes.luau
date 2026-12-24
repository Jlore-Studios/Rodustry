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
--     showed the same again waits longer each time, up to LONG: so a number that changes once in a while is that late at most.
--   - Those that wait take turns, MOST of them in a frame, so that no frame has all of them.
--   - At once: one that is new or was laid out anew (whoever adds something to it does that), that has an action, that the pointer
--     moves over or a finger holds, that is written in or just was, and one with a step in it that a host works on for more than a frame (a
--     chart, a planet).
--   - A key or a button that went down or up is there for one frame only, and any of them may ask for it. So all are acted then.
--     What that changes is drawn at once where it is laid out anew, shows or hides, or lies under the pointer, the rest in the next frames.
--
-- Each has its own time: Time.delta and the frame's length are what went by since it was acted or drawn last. So what fades, fills or
-- counts takes as long as it does upstream.
--
-- With KEEPS false every pane has every frame, and the picture is upstream's.
local Core = require("../core/arc/Core") :: any
local Dialog = require("../core/arc/scene/ui/Dialog") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local DrawList = require("./DrawList") :: any
local Element = require("../core/arc/scene/Element") :: any
local Group = require("../core/arc/scene/Group") :: any
local Num = require("../core/java/Num")
local Obj = require("../core/java/Obj")
local Time = require("../core/arc/util/Time") :: any
local WidgetGroup = require("../core/arc/scene/ui/layout/WidgetGroup") :: any

local f32 = Num.f32
local readu8 = buffer.readu8

local Panes = {}
Panes.__index = Panes

Panes.KEEPS = true

-- In seconds. A dialog is what a player looks at, so it waits no longer than SHORT.
local SHORT, LONG = 1 / 30, 1 / 10
-- How much longer one waits each time that it showed the same.
local GROWS = 1.5
-- How many of those that only had to wait have a frame.
local MOST = 2

-- As DrawList has it.
local STRIDE = 92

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
	-- How long it waits, in seconds.
	wait: number,
	-- Whether it was acted and not drawn since, and whether that has to be in this frame.
	owed: boolean,
	now: boolean,
	-- Whether it has an action, or a step that is never done.
	moving: boolean,
	restless: boolean,
	-- Whether it was to be laid out, and seen, when it was drawn last.
	unlaid: boolean,
	seen: boolean,
	dialog: boolean,
	-- What a host shows it with, and which of them it was when it was put there.
	view: any,
	stacked: number,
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
		-- What the host says of this frame: a key, a button or a finger went down or up, and something moves under the pointer.
		pressed: boolean,
		lively: boolean,
		-- The pane that the pointer was over, and the one that was written in.
		over: Pane?,
		written: Pane?,
		clock: number,
		ticks: number,
		seconds: number,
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
		pressed = false,
		lively = false,
		over = nil :: Pane?,
		written = nil :: Pane?,
		clock = 0,
		ticks = 0,
		seconds = 0,
	}, Panes)
end

-- Has DrawList.call note a step that isn't the same when it looks the same: what a host makes of it may not be done.
local function newList(): any
	local list = DrawList.new()
	list.restless = false
	function list.call(self: any, what: any)
		if what.name ~= "scissor" then
			self.restless = true
		end
		DrawList.call(self, what)
	end
	list:begin()
	return list
end

function Panes.next(self: Panes, seconds: number, ticks: number)
	self.clock += seconds
	self.ticks += ticks
	self.seconds = seconds
	table.clear(self.changed)
	table.clear(self.gone)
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
					wait = 0,
					owed = true,
					now = true,
					moving = false,
					restless = false,
					unlaid = false,
					seen = false,
					dialog = Obj.instanceOf(element, Dialog),
					view = nil,
					stacked = 0,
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
	for _, pane in before do
		-- In no order: a host only takes them off the screen.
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
		pane.moving = true
	end
end

-- Has the pane that an element is in wait no longer than so many seconds.
function Panes.hurry(self: Panes, element: any, seconds: number)
	local pane = self:find(element)
	if pane ~= nil then
		pane.wait = math.min(pane.wait, seconds)
	end
end

-- Whether something in one of them has an action: then there is a frame to be made of it.
function Panes.moves(self: Panes): boolean
	for _, pane in self.panes do
		if pane.moving and pane.element.visibleField and pane.holder.seen then
			return true
		end
	end
	return false
end

-- Forgets what they show, as when the screen has another size: all are drawn and shown.
function Panes.forget(self: Panes)
	for _, pane in self.panes do
		pane.bytes, pane.wait, pane.owed, pane.now = "", 0, true, true
		pane.list.count = -1
	end
end

-- What Scene.act does for the root and all that is in it.
function Panes.act(self: Panes, root: any)
	collect(self, root)
	local scene, graphics = root.stage, Core.graphics :: any
	local seconds, ticks = graphics.deltaTime, Time.delta
	local clock, tickClock, late = self.clock, self.ticks, self.seconds / 2
	local every = not Panes.KEEPS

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
			if pane then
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
		if pane then
			pane.now = true
		end
	end
	self.written = writes

	-- Of those that only had to wait, the ones that did for longest.
	local first: Pane?, second: Pane? = nil, nil
	local firstPast, secondPast = -math.huge, -math.huge
	for _, pane in self.panes do
		if
			every
			or pane.moving
			or pane.restless
			or pane.wait <= 0
			or (pane.element.needsLayoutField and not pane.unlaid)
			or (self.lively and pane.holder.parent == nil)
			or pane.element.visibleField ~= pane.seen
		then
			pane.now = true
		end
		if not pane.now and not self.pressed and pane.seen and pane.holder.seen then
			local past = clock - pane.acted - pane.wait
			if past + late < 0 then
				continue
			elseif pane.wait <= SHORT then
				pane.now = true
			elseif past > firstPast then
				second, secondPast = first, firstPast
				first, firstPast = pane, past
			elseif past > secondPast then
				second, secondPast = pane, past
			end
		end
	end

	for _, pane in self.panes do
		if not pane.holder.seen then
			pane.acted, pane.actedTicks = clock, tickClock
			pane.owed = pane.owed or pane.seen
			pane.now = pane.now or pane.seen
			continue
		end
		-- One that isn't seen only has to be asked whether it is.
		local due = pane.now or self.pressed or not pane.seen or pane == first or pane == second
		if not due then
			continue
		end
		local element = pane.element
		graphics.deltaTime, Time.delta = clock - pane.acted, tickClock - pane.actedTicks
		pane.acted, pane.actedTicks = clock, tickClock
		element:updateVisibility()
		pane.moving = false
		if element.visibleField then
			scene.acted = false
			element:act(graphics.deltaTime)
			pane.moving = scene.acted
			pane.owed = true
			pane.now = pane.now or pane == first or pane == second or not pane.seen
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
local function same(a: any, b: any): boolean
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
	graphics.deltaTime, Time.delta = self.clock - pane.drawn, self.ticks - pane.drawnTicks
	pane.drawn, pane.drawnTicks = self.clock, self.ticks
	pane.owed, pane.now = false, false
	local element, list = pane.element, pane.spare
	-- What a record doesn't use is compared too.
	buffer.fill(list.data, 0, 0, math.min(buffer.len(list.data), list.records * STRIDE))
	list:begin()
	list.restless = false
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
		pane.wait = if pane.dialog then SHORT else math.min(LONG, math.max(SHORT, pane.wait) * GROWS)
		return
	end
	pane.wait = if pane.dialog then 0 else SHORT
	pane.list, pane.spare, pane.bytes = list, pane.list, bytes
	table.insert(self.changed, pane)
end

-- What Scene.draw does for the root and all that is in it. Core.batch is what it was afterwards.
function Panes.draw(self: Panes, root: any, camera: any)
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
	local left = MOST
	for _, pane in self.panes do
		if not pane.owed then
			continue
		end
		local element = pane.element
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
