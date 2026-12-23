--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/Actions.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by arity are optional arguments.

-- Static convenience methods for using pooled actions, intended for static import.
-- @author Nathan Sweet
--
-- The translation:
--   - A form with a duration and one with an interpolation too are the same method: without a duration, it is instant.
--   - repeat(count, action) is repeatInt, since repeat is a Luau keyword.
--   - sequence and parallel take the actions one by one or in an array, as upstream's overloads do.
--   - action(type) takes the class table alone, whose new is upstream's supplier.
local AddAction = require("./AddAction")
local AddListenerAction = require("./AddListenerAction")
local AfterAction = require("./AfterAction")
local AlphaAction = require("./AlphaAction")
local ColorAction = require("./ColorAction")
local DelayAction = require("./DelayAction")
local Interp = require("../../math/Interp")
local LayoutAction = require("./LayoutAction")
local MoveByAction = require("./MoveByAction")
local MoveToAction = require("./MoveToAction")
local OriginAction = require("./OriginAction")
local ParallelAction = require("./ParallelAction")
local Pools = require("../../util/pooling/Pools")
local RemoveAction = require("./RemoveAction")
local RemoveActorAction = require("./RemoveActorAction")
local RemoveListenerAction = require("./RemoveListenerAction")
local RepeatAction = require("./RepeatAction")
local RotateByAction = require("./RotateByAction")
local RotateToAction = require("./RotateToAction")
local RunnableAction = require("./RunnableAction")
local ScaleByAction = require("./ScaleByAction")
local ScaleToAction = require("./ScaleToAction")
local SequenceAction = require("./SequenceAction")
local SizeByAction = require("./SizeByAction")
local SizeToAction = require("./SizeToAction")
local TimeScaleAction = require("./TimeScaleAction")
local TouchableAction = require("./TouchableAction")
local TranslateByAction = require("./TranslateByAction")
local VisibleAction = require("./VisibleAction")

type Interp = Interp.Interp

local Actions = {}

-- Returns a new or pooled action of the specified type.
function Actions.action(type_: any): any
	local action = Pools.obtain(type_, type_.new)
	action:setPool(Pools.get(type_, type_.new))
	return action
end

-- What each transition ends with.
local function timed(action: any, duration: number?, interpolation: Interp?): any
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.addAction(action: any, targetActor: any?): any
	local addAction = Actions.action(AddAction)
	if targetActor ~= nil then
		addAction:setTarget(targetActor)
	end
	addAction:setAction(action)
	return addAction
end

function Actions.removeAction(action: any, targetActor: any?): any
	local removeAction = Actions.action(RemoveAction)
	if targetActor ~= nil then
		removeAction:setTarget(targetActor)
	end
	removeAction:setAction(action)
	return removeAction
end

-- Sets the origin to the center.
function Actions.originCenter(): any
	return OriginAction.new()
end

-- Moves the actor, instantly without a duration.
function Actions.moveTo(x: number, y: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(MoveToAction)
	action:setPosition(x, y)
	return timed(action, duration, interpolation)
end

-- Moves the actor so its corner, side or center is there.
function Actions.moveToAligned(x: number, y: number, alignment: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(MoveToAction)
	action:setPosition(x, y, alignment)
	return timed(action, duration, interpolation)
end

-- Moves the actor by an amount.
function Actions.moveBy(amountX: number, amountY: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(MoveByAction)
	action:setAmount(amountX, amountY)
	return timed(action, duration, interpolation)
end

function Actions.translateTo(amountX: number, amountY: number): any
	local action = Actions.action(RunnableAction)
	action:setRunnable(function()
		action:getActor():setTranslation(amountX, amountY)
	end)
	return action
end

-- Moves the actor's translation by an amount.
function Actions.translateBy(amountX: number, amountY: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(TranslateByAction)
	action:setAmount(amountX, amountY)
	return timed(action, duration, interpolation)
end

-- Sizes the actor.
function Actions.sizeTo(x: number, y: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(SizeToAction)
	action:setSize(x, y)
	return timed(action, duration, interpolation)
end

-- Sizes the actor by an amount.
function Actions.sizeBy(amountX: number, amountY: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(SizeByAction)
	action:setAmount(amountX, amountY)
	return timed(action, duration, interpolation)
end

-- Scales the actor.
function Actions.scaleTo(x: number, y: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(ScaleToAction)
	action:setScale(x, y)
	return timed(action, duration, interpolation)
end

-- Scales the actor by an amount.
function Actions.scaleBy(amountX: number, amountY: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(ScaleByAction)
	action:setAmount(amountX, amountY)
	return timed(action, duration, interpolation)
end

-- Rotates the actor.
function Actions.rotateTo(rotation: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(RotateToAction)
	action:setRotation(rotation)
	return timed(action, duration, interpolation)
end

-- Rotates the actor by an amount.
function Actions.rotateBy(rotationAmount: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(RotateByAction)
	action:setAmount(rotationAmount)
	return timed(action, duration, interpolation)
end

-- Transitions from the color at the time this action starts to the specified color.
function Actions.color(color: any, duration: number?, interpolation: Interp?): any
	local action = Actions.action(ColorAction)
	action:setEndColor(color)
	return timed(action, duration, interpolation)
end

-- Transitions from the alpha at the time this action starts to the specified alpha.
function Actions.alpha(a: number, duration: number?, interpolation: Interp?): any
	local action = Actions.action(AlphaAction)
	action:setAlpha(a)
	return timed(action, duration, interpolation)
end

-- Transitions from the alpha at the time this action starts to an alpha of 0.
function Actions.fadeOut(duration: number, interpolation: Interp?): any
	return Actions.alpha(0, duration, interpolation)
end

-- Transitions from the alpha at the time this action starts to an alpha of 1.
function Actions.fadeIn(duration: number, interpolation: Interp?): any
	return Actions.alpha(1, duration, interpolation)
end

function Actions.show(): any
	return Actions.visible(true)
end

function Actions.hide(): any
	return Actions.visible(false)
end

function Actions.visible(visible: boolean): any
	local action = Actions.action(VisibleAction)
	action:setVisible(visible)
	return action
end

function Actions.touchable(touchable: any): any
	local action = Actions.action(TouchableAction)
	action:touchable(touchable)
	return action
end

function Actions.remove(removeActor: any?): any
	local action = Actions.action(RemoveActorAction)
	if removeActor ~= nil then
		action:setTarget(removeActor)
	end
	return action
end

function Actions.delay(duration: number, delayedAction: any?): any
	local action = Actions.action(DelayAction)
	action:setDuration(duration)
	if delayedAction ~= nil then
		action:setAction(delayedAction)
	end
	return action
end

function Actions.timeScale(scale: number, scaledAction: any): any
	local action = Actions.action(TimeScaleAction)
	action:setScale(scale)
	action:setAction(scaledAction)
	return action
end

-- The actions given one by one, or in an array: an action has a metatable, and an array none.
local function group(type_: any, ...: any): any
	local first = ...
	local actions = if first ~= nil and getmetatable(first) == nil then first else { ... }
	local action = Actions.action(type_)
	for _, each in actions do
		action:addAction(each)
	end
	return action
end

function Actions.sequence(...: any): any
	return group(SequenceAction, ...)
end

function Actions.parallel(...: any): any
	return group(ParallelAction, ...)
end

function Actions.repeatInt(count: number, repeatedAction: any): any
	local action = Actions.action(RepeatAction)
	action:setCount(count)
	action:setAction(repeatedAction)
	return action
end

function Actions.forever(repeatedAction: any): any
	return Actions.repeatInt(RepeatAction.FOREVER, repeatedAction)
end

function Actions.run(runnable: () -> ()): any
	local action = Actions.action(RunnableAction)
	action:setRunnable(runnable)
	return action
end

function Actions.layout(enabled: boolean): any
	local action = Actions.action(LayoutAction)
	action:setLayoutEnabled(enabled)
	return action
end

function Actions.after(action: any): any
	local afterAction = Actions.action(AfterAction)
	afterAction:setAction(action)
	return afterAction
end

function Actions.addListener(listener: any, capture: boolean, targetActor: any?): any
	local addAction = Actions.action(AddListenerAction)
	if targetActor ~= nil then
		addAction:setTarget(targetActor)
	end
	addAction:setListener(listener)
	addAction:setCapture(capture)
	return addAction
end

function Actions.removeListener(listener: any, capture: boolean, targetActor: any?): any
	local addAction = Actions.action(RemoveListenerAction)
	if targetActor ~= nil then
		addAction:setTarget(targetActor)
	end
	addAction:setListener(listener)
	addAction:setCapture(capture)
	return addAction
end

return Actions
