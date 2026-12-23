--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/Group.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but fill(cons), which needs Table.

-- 2D scene graph node that may contain other actors.
--
-- Actors have a z-order equal to the order they were inserted into the group. Actors inserted later will be drawn on top
-- of actors added earlier. Touch events that hit more than one actor are distributed to topmost actors first.
-- @author mzechner
-- @author Nathan Sweet
--
-- The translation:
--   - fill(DrawRect) is fillDrawRect, find(Boolf) is findBoolf, and swapActor(int, int) is swapActorInt.
--   - Group is abstract in Java. Group.new() is a Group made in place.
--   - Partial: fill(cons) and fill(background, cons) are not yet ported: they add a Table.
local Affine2 = require("../math/Affine2")
local Draw = require("../graphics/g2d/Draw")
local Element = require("./Element")
local Mat = require("../math/Mat")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local SnapshotSeq = require("../struct/SnapshotSeq")
local Touchable = require("./event/Touchable")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32

local Group = setmetatable({}, Element)
Group.__index = Group

export type Group = any
type Element = Element.Element

Group.className = "Group"

local tmp = Vec2.new()

function Group.construct(self: Group)
	Element.construct(self)
	self.children = SnapshotSeq.new(true, 4)
	self.worldTransform = Affine2.new()
	self.computedTransform = Mat.new()
	self.oldTransform = Mat.new()
	self.transform = false
	self.cullingArea = nil
end

function Group.new(): Group
	local self = setmetatable({}, Group)
	Group.construct(self)
	return self
end

function Group.act(self: Group, delta: number)
	Element.act(self, delta)
	local children = self.children
	local actors = children:begin()
	for i = 1, children.size do
		actors[i]:updateVisibility()
		if actors[i].visibleField then
			actors[i]:act(delta)
		end
	end
	children:end_()
end

-- Draws the group and its children. The default implementation calls applyTransform(transform) if needed, then
-- drawChildren(), then resetTransform() if needed.
function Group.draw(self: Group)
	if self.transform then
		self:applyTransform(self:computeTransform())
	end
	self:drawChildren()
	if self.transform then
		self:resetTransform()
	end
end

-- Whether to draw a child: without a culling area, or if it is inside it, or never culled.
local function shown(cullingArea: any, child: any, cx: number, cy: number): boolean
	if cullingArea == nil or not child.cullable then
		return true
	end
	return cx <= f32(cullingArea.x + cullingArea.width)
		and cy <= f32(cullingArea.y + cullingArea.height)
		and f32(cx + child.width) >= cullingArea.x
		and f32(cy + child.height) >= cullingArea.y
end

-- Draws all children. applyTransform(transform) should be called before and resetTransform() after this method if
-- transform is true. If transform is false these methods don't need to be called, children positions are temporarily
-- offset by the group position when drawn. This method avoids drawing children completely outside the culling area, if
-- set.
function Group.drawChildren(self: Group)
	self.parentAlpha = f32(self.parentAlpha * self.color.a)
	local children = self.children
	local actors = children:begin()
	local cullingArea = self.cullingArea

	if self.transform then
		for i = 1, children.size do
			local child = actors[i]
			child.parentAlpha = self.parentAlpha
			if not child.visibleField then
				continue
			end
			local cx, cy = child.x, child.y
			child.x = f32(cx + child.translation.x)
			child.y = f32(cy + child.translation.y)
			if shown(cullingArea, child, cx, cy) then
				child:draw()
			end
			child.x = f32(child.x - child.translation.x)
			child.y = f32(child.y - child.translation.y)
		end
	else
		-- No transform for this group, offset each child.
		local offsetX, offsetY = self.x, self.y
		self.x = 0
		self.y = 0
		for i = 1, children.size do
			local child = actors[i]
			child.parentAlpha = self.parentAlpha
			if not child.visibleField then
				continue
			end
			local cx, cy = child.x, child.y
			if shown(cullingArea, child, cx, cy) then
				child.x = f32(f32(cx + offsetX) + child.translation.x)
				child.y = f32(f32(cy + offsetY) + child.translation.y)
				child:draw()
				child.x = cx
				child.y = cy
			end
		end
		self.x = offsetX
		self.y = offsetY
	end
	children:end_()
end

-- Returns the transform for this group's coordinate system.
function Group.computeTransform(self: Group): any
	local worldTransform = self.worldTransform
	local originX, originY = self.originX, self.originY
	worldTransform:setToTrnRotScl(f32(self.x + originX), f32(self.y + originY), self.rotation, self.scaleX, self.scaleY)
	if originX ~= 0 or originY ~= 0 then
		worldTransform:translate(-originX, -originY)
	end

	-- Find the first parent that transforms.
	local parentGroup = self.parent
	while parentGroup ~= nil do
		if parentGroup.transform then
			break
		end
		parentGroup = parentGroup.parent
	end
	if parentGroup ~= nil then
		worldTransform:preMul(parentGroup.worldTransform)
	end

	self.computedTransform:set(worldTransform)
	return self.computedTransform
end

-- Set the batch's transformation matrix, often with the result of computeTransform(). Note this causes the batch to be
-- flushed. resetTransform() will restore the transform to what it was before this call.
function Group.applyTransform(self: Group, transform: any)
	self.oldTransform:set(Draw.trans())
	Draw.trans(transform)
end

-- Restores the batch transform to what it was before applyTransform(transform). Note this causes the batch to be flushed.
function Group.resetTransform(self: Group)
	Draw.trans(self.oldTransform)
end

-- @return May be null.
-- @see #setCullingArea(Rect)
function Group.getCullingArea(self: Group): any
	return self.cullingArea
end

-- Children completely outside of this rectangle will not be drawn. This is only valid for use with unrotated and unscaled
-- actors.
-- @param cullingArea May be null.
function Group.setCullingArea(self: Group, cullingArea: any)
	self.cullingArea = cullingArea
end

function Group.hit(self: Group, x: number, y: number, touchable: boolean): Element?
	if touchable and self.touchableField == Touchable.disabled then
		return nil
	end
	local point = tmp
	local children = self.children
	local childrenArray = children.items
	local cullingArea = self.cullingArea
	for i = children.size, 1, -1 do
		local child = childrenArray[i]
		-- TODO: this optimization may be incorrect, needs further testing.
		if
			not child.visibleField
			or (
				child.cullable
				and cullingArea ~= nil
				and not cullingArea:overlaps(
					f32(child.x + child.translation.x),
					f32(child.y + child.translation.y),
					child.width,
					child.height
				)
			)
		then
			continue
		end
		child:parentToLocalCoordinates(point:set(x, y))
		local hit = child:hit(point.x, point.y, touchable)
		if hit ~= nil then
			return hit
		end
	end
	return Element.hit(self, x, y, touchable)
end

-- Called when actors are added to or removed from the group.
function Group.childrenChanged(_self: Group) end

-- Recursively iterates through every child of this group.
function Group.forEach(self: Group, cons: (Element) -> ())
	for _, e in self:getChildren() do
		cons(e)
		if Obj.instanceOf(e, Group) then
			e:forEach(cons)
		end
	end
end

-- Adds an element that covers this group and draws with rect(x, y, width, height).
function Group.fillDrawRect(self: Group, rect: (number, number, number, number) -> ()): Element
	local e = Element.new()
	function e.draw(_: any)
		rect(0, 0, self.width, self.height)
	end
	e:setFillParent(true)
	-- usually this area is used for drawing, and should not capture touch events
	e.touchableField = Touchable.disabled
	self:addChild(e)
	return e
end

-- fill(cons) and fill(background, cons): adds and returns a table. This table will fill the whole scene.
function Group.fill(_self: Group, _a: any, _cons: any?)
	error("Group: not yet ported (fill, which needs Table)", 2)
end

-- What each way to add starts with: whether the actor was already a child, once it has left its old parent.
local function isChild(self: Group, actor: Element): boolean
	if actor.parent ~= nil then
		if actor.parent == self then
			return true
		end
		actor.parent:removeChild(actor, false)
	end
	return false
end

-- And what each ends with.
local function added(self: Group, actor: Element)
	actor.parent = self
	actor:setScene(self:getScene())
	self:childrenChanged()
end

-- Adds an actor as a child of this group, removing it from its previous parent. If the actor is already a child of this
-- group, no changes are made.
function Group.addChild(self: Group, actor: Element)
	if isChild(self, actor) then
		return
	end
	self.children:add(actor)
	added(self, actor)
end

-- Adds an actor as a child of this group at a specific index, removing it from its previous parent. If the actor is
-- already a child of this group, no changes are made.
-- @param index May be greater than the number of children.
function Group.addChildAt(self: Group, index: number, actor: Element)
	if isChild(self, actor) then
		return
	end
	if index >= self.children.size then
		self.children:add(actor)
	else
		self.children:insert(index, actor)
	end
	added(self, actor)
end

-- Adds an actor as a child of this group immediately before another child actor, removing it from its previous parent. If
-- the actor is already a child of this group, no changes are made.
function Group.addChildBefore(self: Group, actorBefore: Element, actor: Element)
	if isChild(self, actor) then
		return
	end
	local index = self.children:indexOf(actorBefore, true)
	self.children:insert(index, actor)
	added(self, actor)
end

-- Adds an actor as a child of this group immediately after another child actor, removing it from its previous parent. If
-- the actor is already a child of this group, no changes are made.
function Group.addChildAfter(self: Group, actorAfter: Element, actor: Element)
	if isChild(self, actor) then
		return
	end
	local index = self.children:indexOf(actorAfter, true)
	if index == self.children.size then
		self.children:add(actor)
	else
		self.children:insert(index + 1, actor)
	end
	added(self, actor)
end

-- Removes an actor from this group. If the actor will not be used again and has actions, they should be cleared so the
-- actions will be returned to their pool, if any. This is not done automatically.
-- @param unfocus If true, Scene:unfocus(actor) is called. True unless it is given.
-- @return true if the actor was removed from this group.
function Group.removeChild(self: Group, actor: Element, unfocus: boolean?): boolean
	if not self.children:remove(actor, true) then
		return false
	end
	if unfocus ~= false then
		local stage = self:getScene()
		if stage ~= nil then
			stage:unfocus(actor)
		end
	end
	actor.parent = nil
	actor:setScene(nil)
	self:childrenChanged()
	return true
end

-- Removes all actors from this group.
function Group.clearChildren(self: Group)
	local stage = self:getScene()
	local children = self.children
	local actors = children:begin()
	for i = 1, children.size do
		local child = actors[i]
		if stage ~= nil then
			stage:unfocus(child)
		end
		child:setScene(nil)
		child.parent = nil
	end
	children:end_()
	children:clear()
	self:childrenChanged()
end

-- Removes all children, actions, and listeners from this group.
function Group.clear(self: Group)
	Element.clear(self)
	self:clearChildren()
end

-- Returns the first actor found with the specified name. Note this recursively compares the name of every actor in the
-- group.
function Group.find(self: Group, name: string): Element?
	local children = self.children
	for _, child in children do
		if name == child.name then
			return child
		end
	end
	for _, child in children do
		if Obj.instanceOf(child, Group) then
			local actor = child:find(name)
			if actor ~= nil then
				return actor
			end
		end
	end
	return nil
end

-- Finds only visible elements.
function Group.findVisible(self: Group, name: string): Element?
	local children = self.children
	for _, child in children do
		if name == child.name and child.visibleField then
			return child
		end
	end
	for _, child in children do
		if Obj.instanceOf(child, Group) and child.visibleField then
			local actor = child:findVisible(name)
			if actor ~= nil then
				return actor
			end
		end
	end
	return nil
end

-- Find element by a predicate.
function Group.findBoolf(self: Group, pred: (Element) -> boolean): Element?
	local children = self.children
	for _, child in children do
		if pred(child) then
			return child
		end
	end
	for _, child in children do
		if Obj.instanceOf(child, Group) then
			local actor = child:findBoolf(pred)
			if actor ~= nil then
				return actor
			end
		end
	end
	return nil
end

function Group.setScene(self: Group, stage: any)
	Element.setScene(self, stage)
	local childrenArray = self.children.items
	for i = 1, self.children.size do
		childrenArray[i]:setScene(stage) -- A stack overflow here means the group is its own ancestor.
	end
end

-- Swaps two actors by index. Returns false if the swap did not occur because the indexes were out of bounds.
function Group.swapActorInt(self: Group, first: number, second: number): boolean
	local maxIndex = self.children.size
	if first < 0 or first >= maxIndex then
		return false
	end
	if second < 0 or second >= maxIndex then
		return false
	end
	self.children:swap(first, second)
	return true
end

-- Swaps two actors. Returns false if the swap did not occur because the actors are not children of this group.
function Group.swapActor(self: Group, first: Element, second: Element): boolean
	local firstIndex = self.children:indexOf(first, true)
	local secondIndex = self.children:indexOf(second, true)
	if firstIndex == -1 or secondIndex == -1 then
		return false
	end
	self.children:swap(firstIndex, secondIndex)
	return true
end

-- Returns an ordered list of child actors in this group.
function Group.getChildren(self: Group): any
	return self.children
end

function Group.hasChildren(self: Group): boolean
	return self.children.size > 0
end

function Group.isTransform(self: Group): boolean
	return self.transform
end

-- When true (the default), the Batch is transformed so children are drawn in their parent's coordinate system. This has a
-- performance impact because Batch:flush() must be done before and after the transform. If the actors in a group are not
-- rotated or scaled, then the transform for the group can be set to false. In this case, each child's position will be
-- offset by the group's position for drawing, causing the children to appear in the correct location even though the Batch
-- has not been transformed.
function Group.setTransform(self: Group, transform: boolean)
	self.transform = transform
end

-- Converts coordinates for this group to those of a descendant actor. The descendant does not need to be a direct child.
function Group.localToDescendantCoordinates(self: Group, descendant: Element, localCoords: any): any
	local parent = descendant.parent
	if parent == nil then
		error("IllegalArgumentException: Child is not a descendant: " .. descendant:toString(), 2)
	end
	-- First convert to the actor's parent coordinates.
	if parent ~= self then
		self:localToDescendantCoordinates(parent, localCoords)
	end
	-- Then from each parent down to the descendant.
	descendant:parentToLocalCoordinates(localCoords)
	return localCoords
end

local function describe(self: Group, lines: { string }, prefix: string, indent: number)
	table.insert(lines, prefix .. Element.toString(self))
	local children = self.children
	local actors = children:begin()
	for i = 1, children.size do
		local actor = actors[i]
		local bars = string.rep("|  ", indent)
		if Obj.instanceOf(actor, Group) then
			describe(actor, lines, bars, indent + 1)
		else
			table.insert(lines, bars .. actor:toString())
		end
	end
	children:end_()
end

-- Returns a description of the actor hierarchy, recursively.
function Group.toString(self: Group): string
	local lines = {}
	describe(self, lines, "", 1)
	return table.concat(lines, "\n")
end

return Group
