--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/Tooltip.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the three constructors are one, the field show is showField, and later() makes the container when it is first asked for.

-- A listener that shows a tooltip element when another element is hovered over with the mouse.
-- @author Nathan Sweet
local Actions = require("../actions/Actions")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local InputListener = require("../event/InputListener")
local Interp = require("../../math/Interp")
local Num = require("../../../java/Num")
local Table = require("./layout/Table")
local Timer = require("../../util/Timer")
local Touchable = require("../event/Touchable")
local Vec2 = require("../../math/geom/Vec2")

local f32 = Num.f32
local A_TWENTIETH, A_TENTH, A_FIFTH, SHORT = f32(0.05), f32(0.1), f32(0.2), f32(0.15)

local Tooltip: any = setmetatable({}, InputListener)

-- Makes the container and fills it.
local function make(self: any): any
	local container = Table.new()
	-- Before contents, which may ask for it.
	rawset(self, "container", container)
	function container.act(own: any, delta: number)
		Table.act(own, delta)
		local targetActor = self.targetActor
		if targetActor ~= nil and targetActor:getScene() == nil then
			own:remove()
		end
	end
	local contents = self.contents
	self.contents = nil
	contents(container)
	--make scale/alpha small for fade in
	container.color.a = A_FIFTH
	container:setScale(A_TWENTIETH)
	container.touchableField = Touchable.disabled
	return container
end

-- One that Tooltip.later made has contents until something first reads its container.
function Tooltip.__index(self: any, key: any): any
	if key == "container" and rawget(self, "contents") ~= nil then
		return make(self)
	end
	return Tooltip[key]
end

export type Tooltip = any

local Tooltips: any = {}
Tooltips.__index = Tooltips
Tooltip.Tooltips = Tooltips

export type Tooltips = any

local tmp = Vec2.new()

-- All but the container.
local function setUp(self: any, contents: (any) -> (), by: any)
	local show = if type(by) == "function" then by else nil
	self.manager = if by == nil or show ~= nil then Tooltips.getInstance() else by
	self.allowMobile = false
	self.instant = true
	self.always = false
	self.targetActor = nil
	self.showField = show

	self.contents = contents
end

-- contents fills the container. by: the Tooltips that manage it, their instance if it's left out, or what to run each time
-- it's shown.
function Tooltip.construct(self: any, contents: (any) -> (), by: any)
	setUp(self, contents, by)
	make(self)
end

function Tooltip.new(contents: (any) -> (), by: any): Tooltip
	local self = setmetatable({}, Tooltip)
	Tooltip.construct(self, contents, by)
	return self
end

-- Tooltip.new, but contents is only called once something asks for the container, as when it is shown. A dialog with hundreds of
-- icons has one for each, and next to none are ever seen. It is for contents that do nothing but fill the container.
function Tooltip.later(contents: (any) -> (), by: any): Tooltip
	local self = setmetatable({}, Tooltip)
	setUp(self, contents, by)
	return self
end

function Tooltip.getManager(self: Tooltip): Tooltips
	return self.manager
end

function Tooltip.getContainer(self: Tooltip): any
	return self.container
end

-- If true, this tooltip is shown without delay when hovered.
function Tooltip.setInstant(self: Tooltip, instant: boolean)
	self.instant = instant
end

-- If true, this tooltip is shown even when tooltips are not enabled.
function Tooltip.setAlways(self: Tooltip, always: boolean)
	self.always = always
end

function Tooltip.touchDown(self: Tooltip, event: any, x: number, y: number, _pointer: number, _button: any): boolean
	if self.allowMobile and Core.app:isMobile() then
		self:show(event.listenerActor, x, y)
	end

	if self.instant then
		self.container:toFront()
		return true
	end
	self.manager:touchDown(self)
	return true
end

function Tooltip.touchUp(self: Tooltip, _event: any, _x: number, _y: number, _pointer: number, _button: any)
	--hide tooltip on touch up on mobile, since
	if Core.app:isMobile() and self.allowMobile then
		self:hide()
	end
end

function Tooltip.mouseMoved(self: Tooltip, event: any, x: number, y: number): boolean
	if self.container:hasParent() then
		return false
	end
	self:setContainerPosition(event.listenerActor, x, y)
	return true
end

function Tooltip.setContainerPosition(self: Tooltip, element: any, x: number, y: number)
	self.targetActor = element
	local stage = element:getScene()
	if stage == nil then
		return
	end

	local container, manager = self.container, self.manager
	container:pack()
	local offsetX, offsetY, dist = manager.offsetX, manager.offsetY, manager.edgeDistance
	local point =
		element:localToStageCoordinates(tmp:set(f32(x + offsetX), f32(f32(y - offsetY) - container:getHeight())))
	if point.y < dist then
		point = element:localToStageCoordinates(tmp:set(f32(x + offsetX), f32(y + offsetY)))
	end
	if point.x < dist then
		point.x = dist
	end
	if f32(point.x + container:getWidth()) > f32(stage:getWidth() - dist) then
		point.x = f32(f32(stage:getWidth() - dist) - container:getWidth())
	end
	if f32(point.y + container:getHeight()) > f32(stage:getHeight() - dist) then
		point.y = f32(f32(stage:getHeight() - dist) - container:getHeight())
	end
	container:setPosition(point.x, point.y)

	point = element:localToStageCoordinates(tmp:set(f32(element:getWidth() / 2), f32(element:getHeight() / 2)))
	point:sub(container.x, container.y)
	container:setOrigin(point.x, point.y)
end

function Tooltip.enter(self: Tooltip, event: any, x: number, y: number, pointer: number, fromActor: any)
	if Core.app:isMobile() then
		return
	end
	if (pointer ~= -1 or Core.input:isTouched()) and not self.allowMobile then
		return
	end
	local element = event.listenerActor
	if fromActor ~= nil and fromActor:isDescendantOf(element) then
		return
	end

	self:show(element, x, y)
end

function Tooltip.exit(self: Tooltip, event: any, _x: number, _y: number, _pointer: number, toActor: any)
	--on mobile, tooltips only hide once you stop holding.
	if self.allowMobile and Core.app:isMobile() then
		return
	end
	if toActor ~= nil and toActor:isDescendantOf(event.listenerActor) then
		return
	end
	self:hide()
end

function Tooltip.show(self: Tooltip, element: any, x: number, y: number)
	self:setContainerPosition(element, x, y)
	self.manager:enter(self)
	self.container:pack()

	if self.showField ~= nil then
		self.showField()
	end
end

function Tooltip.hide(self: Tooltip)
	self.manager:hide(self)
end

-- Keeps track of an application's tooltips.
-- @author Nathan Sweet
local instance: any = nil

function Tooltips.construct(self: any)
	-- Default text tooltip provider.
	self.textProvider = function(text: string): Tooltip
		return Tooltip.new(function(t: any)
			t:add(text)
		end)
	end
	-- Seconds from when an element is hovered to when the tooltip is shown. Default is 2.
	self.initialTime = 2
	-- Once a tooltip is shown, this is used instead of initialTime. Default is 0.
	self.subsequentTime = 0
	-- Seconds to use subsequentTime. Default is 1.5.
	self.resetTime = 1.5
	-- If false, tooltips will not be shown. Default is true.
	self.enabled = true
	-- If false, tooltips will be shown without animations.
	self.animations = false
	-- The distance from the mouse position to offset the tooltip element. Default is 15,19.
	self.offsetX, self.offsetY = 15, 19
	-- The distance from the tooltip element position to the edge of the screen where the element will be shown on the other
	-- side of the mouse cursor. Default is 7.
	self.edgeDistance = 7

	self.time = self.initialTime
	self.resetTask = Timer.Task.new(function()
		self.time = self.initialTime
	end)

	self.showTooltip = nil
	self.showTask = Timer.Task.new(function()
		local showTooltip = self.showTooltip
		if showTooltip == nil then
			return
		end

		local stage = showTooltip.targetActor:getScene()
		if stage == nil then
			return
		end
		stage:add(showTooltip.container)
		showTooltip.container:toFront()

		showTooltip.container:clearActions()
		self:showAction(showTooltip)

		if not showTooltip.instant then
			self.time = self.subsequentTime
			self.resetTask:cancel()
		end
	end)
end

function Tooltips.new(): Tooltips
	local self = setmetatable({}, Tooltips)
	Tooltips.construct(self)
	return self
end

function Tooltips.getInstance(): Tooltips
	if instance == nil then
		instance = Tooltips.new()
	end
	return instance
end

-- Not upstream's: the next getInstance() makes another, for a game that starts after another one's application is gone.
-- The tasks of an instance belong to the application it was made in.
function Tooltips.forgetInstance()
	instance = nil
end

-- mobile: whether it's allowed on mobile. Its own setting if it's left out.
function Tooltips.create(self: Tooltips, text: string, mobile: boolean?): Tooltip
	local result = self.textProvider(text)
	if mobile ~= nil then
		result.allowMobile = mobile
	end
	return result
end

function Tooltips.touchDown(self: Tooltips, tooltip: Tooltip)
	self.showTask:cancel()
	if tooltip.container:remove() then
		self.resetTask:cancel()
	end
	self.resetTask.run()
	if self.enabled or tooltip.always then
		self.showTooltip = tooltip
		Timer.schedule(self.showTask, self.time)
	end
end

function Tooltips.enter(self: Tooltips, tooltip: Tooltip)
	self.showTooltip = tooltip
	self.showTask:cancel()
	if self.enabled or tooltip.always then
		if self.time == 0 or tooltip.instant then
			self.showTask.run()
		else
			Timer.schedule(self.showTask, self.time)
		end
	end
end

function Tooltips.hide(self: Tooltips, tooltip: Tooltip)
	self.showTooltip = nil
	self.showTask:cancel()
	if tooltip.container:hasParent() then
		self:hideAction(tooltip)
		self.resetTask:cancel()
		Timer.schedule(self.resetTask, self.resetTime)
	end
end

-- Called when tooltip is shown. Default implementation sets actions to animate showing.
function Tooltips.showAction(self: Tooltips, tooltip: Tooltip)
	local actionTime = if self.animations then (if self.time > 0 then 0.5 else SHORT) else A_TENTH
	tooltip.container:setTransform(true)
	tooltip.container:addAction(
		Actions.parallel(Actions.fadeIn(actionTime, Interp.fade), Actions.scaleTo(1, 1, actionTime, Interp.fade))
	)
end

-- Called when tooltip is hidden. Default implementation sets actions to animate hiding and to remove the element from the
-- stage when the actions are complete. A subclass must at least remove the element.
function Tooltips.hideAction(_self: Tooltips, tooltip: Tooltip)
	tooltip.container:addAction(
		Actions.sequence(
			Actions.parallel(
				Actions.alpha(A_FIFTH, A_FIFTH, Interp.fade),
				Actions.scaleTo(A_TWENTIETH, A_TWENTIETH, A_FIFTH, Interp.fade)
			),
			Actions.remove()
		)
	)
end

-- Shows all tooltips on hover without a delay for resetTime seconds.
function Tooltips.instant(self: Tooltips)
	self.time = 0
	self.showTask.run()
	self.showTask:cancel()
end
Class.define(Tooltips, {
	name = "arc.scene.ui.Tooltip$Tooltips",
	kind = "class",
	make = "0",
	opaque = true,
})
table.freeze(Tooltips)

return table.freeze(Tooltip) :: any
