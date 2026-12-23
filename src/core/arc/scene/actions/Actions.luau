--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/Actions.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are optional arguments, and repeat is repeatInt.

-- Static convenience methods for using pooled actions, intended for static import.
-- @author Nathan Sweet
--
-- The overloads differ in how many arguments they take: an action with a duration is instant without one, and a target
-- actor is the actor an action is added to without one. sequence(...) and parallel(...) take any number of actions, and
-- repeat(int, Action) is repeatInt, since repeat is a Luau keyword.
local AddAction = require("./AddAction")
local AddListenerAction = require("./AddListenerAction")
local AfterAction = require("./AfterAction")
local AlphaAction = require("./AlphaAction")
local ColorAction = require("./ColorAction")
local DelayAction = require("./DelayAction")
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

local Actions = {}

-- Returns a new or pooled action of the specified type.
function Actions.action(class: any, supplier: () -> any): any
	local action = Pools.obtain(class, supplier)
	action:setPool(Pools.get(class, supplier))
	return action
end

function Actions.addAction(action: any, targetActor: any): any
	local addAction = Actions.action(AddAction, AddAction.new)
	if targetActor ~= nil then
		addAction:setTarget(targetActor)
	end
	addAction:setAction(action)
	return addAction
end

function Actions.removeAction(action: any, targetActor: any): any
	local removeAction = Actions.action(RemoveAction, RemoveAction.new)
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

function Actions.moveTo(x: number, y: number, duration: number?, interpolation: any): any
	local action = Actions.action(MoveToAction, MoveToAction.new)
	action:setPosition(x, y)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.moveToAligned(x: number, y: number, alignment: number, duration: number?, interpolation: any): any
	local action = Actions.action(MoveToAction, MoveToAction.new)
	action:setPosition(x, y, alignment)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.moveBy(amountX: number, amountY: number, duration: number?, interpolation: any): any
	local action = Actions.action(MoveByAction, MoveByAction.new)
	action:setAmount(amountX, amountY)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.translateTo(amountX: number, amountY: number): any
	local action = Actions.action(RunnableAction, RunnableAction.new)
	action:setRunnable(function()
		action:getActor():setTranslation(amountX, amountY)
	end)
	return action
end

function Actions.translateBy(amountX: number, amountY: number, duration: number?, interpolation: any): any
	local action = Actions.action(TranslateByAction, TranslateByAction.new)
	action:setAmount(amountX, amountY)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.sizeTo(x: number, y: number, duration: number?, interpolation: any): any
	local action = Actions.action(SizeToAction, SizeToAction.new)
	action:setSize(x, y)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.sizeBy(amountX: number, amountY: number, duration: number?, interpolation: any): any
	local action = Actions.action(SizeByAction, SizeByAction.new)
	action:setAmount(amountX, amountY)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.scaleTo(x: number, y: number, duration: number?, interpolation: any): any
	local action = Actions.action(ScaleToAction, ScaleToAction.new)
	action:setScale(x, y)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.scaleBy(amountX: number, amountY: number, duration: number?, interpolation: any): any
	local action = Actions.action(ScaleByAction, ScaleByAction.new)
	action:setAmount(amountX, amountY)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.rotateTo(rotation: number, duration: number?, interpolation: any): any
	local action = Actions.action(RotateToAction, RotateToAction.new)
	action:setRotation(rotation)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

function Actions.rotateBy(rotationAmount: number, duration: number?, interpolation: any): any
	local action = Actions.action(RotateByAction, RotateByAction.new)
	action:setAmount(rotationAmount)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

-- Transitions from the color at the time this action starts to the specified color.
function Actions.color(color: any, duration: number?, interpolation: any): any
	local action = Actions.action(ColorAction, ColorAction.new)
	action:setEndColor(color)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

-- Transitions from the alpha at the time this action starts to the specified alpha.
function Actions.alpha(a: number, duration: number?, interpolation: any): any
	local action = Actions.action(AlphaAction, AlphaAction.new)
	action:setAlpha(a)
	action:setDuration(duration or 0)
	action:setInterpolation(interpolation)
	return action
end

-- Transitions from the alpha at the time this action starts to an alpha of 0.
function Actions.fadeOut(duration: number, interpolation: any): any
	return Actions.alpha(0, duration, interpolation)
end

-- Transitions from the alpha at the time this action starts to an alpha of 1.
function Actions.fadeIn(duration: number, interpolation: any): any
	return Actions.alpha(1, duration, interpolation)
end

function Actions.show(): any
	return Actions.visible(true)
end

function Actions.hide(): any
	return Actions.visible(false)
end

function Actions.visible(visible: boolean): any
	local action = Actions.action(VisibleAction, VisibleAction.new)
	action:setVisible(visible)
	return action
end

function Actions.touchable(touchable: any): any
	local action = Actions.action(TouchableAction, TouchableAction.new)
	action:touchable(touchable)
	return action
end

function Actions.remove(removeActor: any): any
	local action = Actions.action(RemoveActorAction, RemoveActorAction.new)
	if removeActor ~= nil then
		action:setTarget(removeActor)
	end
	return action
end

function Actions.delay(duration: number, delayedAction: any): any
	local action = Actions.action(DelayAction, DelayAction.new)
	action:setDuration(duration)
	if delayedAction ~= nil then
		action:setAction(delayedAction)
	end
	return action
end

function Actions.timeScale(scale: number, scaledAction: any): any
	local action = Actions.action(TimeScaleAction, TimeScaleAction.new)
	action:setScale(scale)
	action:setAction(scaledAction)
	return action
end

local function filled(class: any, ...: any): any
	local action = Actions.action(class, class.new)
	for i = 1, select("#", ...) do
		action:addAction((select(i, ...)))
	end
	return action
end

function Actions.sequence(...: any): any
	return filled(SequenceAction, ...)
end

function Actions.parallel(...: any): any
	return filled(ParallelAction, ...)
end

function Actions.repeatInt(count: number, repeatedAction: any): any
	local action = Actions.action(RepeatAction, RepeatAction.new)
	action:setCount(count)
	action:setAction(repeatedAction)
	return action
end

function Actions.forever(repeatedAction: any): any
	return Actions.repeatInt(RepeatAction.FOREVER, repeatedAction)
end

function Actions.run(runnable: () -> ()): any
	local action = Actions.action(RunnableAction, RunnableAction.new)
	action:setRunnable(runnable)
	return action
end

function Actions.layout(enabled: boolean): any
	local action = Actions.action(LayoutAction, LayoutAction.new)
	action:setLayoutEnabled(enabled)
	return action
end

function Actions.after(action: any): any
	local afterAction = Actions.action(AfterAction, AfterAction.new)
	afterAction:setAction(action)
	return afterAction
end

local function listening(class: any, listener: any, capture: boolean, targetActor: any): any
	local action = Actions.action(class, class.new)
	if targetActor ~= nil then
		action:setTarget(targetActor)
	end
	action:setListener(listener)
	action:setCapture(capture)
	return action
end

function Actions.addListener(listener: any, capture: boolean, targetActor: any): any
	return listening(AddListenerAction, listener, capture, targetActor)
end

function Actions.removeListener(listener: any, capture: boolean, targetActor: any): any
	return listening(RemoveListenerAction, listener, capture, targetActor)
end

return table.freeze(Actions)
