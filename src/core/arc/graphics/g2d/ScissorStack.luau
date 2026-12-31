--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/ScissorStack.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the scissor is a step for the host,
-- and one may ask whether there is any.

-- A stack of Rects to be used for clipping. When a new rectangle is pushed onto the stack, it will be merged with the
-- current top of stack. The minimum area of overlap is then set as the real top of the stack.
-- @author mzechner
--
-- The translation:
--   - Gl's scissor test is the host's: Core.batch:call({ name = "scissor", x, y, width, height }), in screen pixels from
--     the bottom left, and { name = "scissor" } alone when nothing is clipped. That call flushes first, as push and pop
--     do.
--   - calculateScissors(camera, transform, area, scissor) and the one that takes a viewport are one method: the viewport
--     goes last.
local Core = require("../../Core")
local Mat = require("../../math/Mat")
local Num = require("../../../java/Num")
local Rect = require("../../math/geom/Rect")
local Seq = require("../../struct/Seq")
local Tmp = require("../../util/Tmp")
local Vec2 = require("../../math/geom/Vec2")

local f32, toInt = Num.f32, Num.toInt

local ScissorStack = {}

local viewport = Rect.new()
local tmp = Vec2.new()
local scissors: any = Seq.new()

-- Math.round(float).
local function round(value: number): number
	return math.floor(value + 0.5)
end

local function apply(scissor: any)
	Core.batch:call({
		name = "scissor",
		x = toInt(scissor.x),
		y = toInt(scissor.y),
		width = toInt(scissor.width),
		height = toInt(scissor.height),
	})
end

local function fix(rect: any)
	rect.x = round(rect.x)
	rect.y = round(rect.y)
	rect.width = round(rect.width)
	rect.height = round(rect.height)
	if rect.width < 0 then
		rect.width = -rect.width
		rect.x -= rect.width
	end
	if rect.height < 0 then
		rect.height = -rect.height
		rect.y -= rect.height
	end
end

-- Pushes a new scissor Rect onto the stack, merging it with the current top of the stack. The minimal area of overlap
-- between the top of stack rectangle and the provided rectangle is pushed onto the stack. Returns true if the scissors
-- were pushed, and false if the scissor area was zero: then the scissors were not pushed and no drawing should occur.
function ScissorStack.push(scissor: any): boolean
	fix(scissor)

	if scissors.size == 0 then
		if scissor.width < 1 or scissor.height < 1 then
			return false
		end
	else
		-- merge scissors
		local parent = scissors:get(scissors.size - 1)
		local minX = math.max(parent.x, scissor.x)
		local maxX = math.min(parent.x + parent.width, scissor.x + scissor.width)
		if maxX - minX < 1 then
			return false
		end

		local minY = math.max(parent.y, scissor.y)
		local maxY = math.min(parent.y + parent.height, scissor.y + scissor.height)
		if maxY - minY < 1 then
			return false
		end

		scissor.x = minX
		scissor.y = minY
		scissor.width = maxX - minX
		scissor.height = math.max(1, maxY - minY)
	end

	scissors:add(scissor)
	apply(scissor)
	return true
end

-- Pops the current scissor rectangle from the stack and sets the new scissor area to the new top of stack rectangle. In
-- case no more rectangles are on the stack, nothing is clipped.
function ScissorStack.pop(): any
	local old = scissors:pop()
	if scissors.size == 0 then
		Core.batch:call({ name = "scissor" })
	else
		apply(scissors:peek())
	end
	return old
end

function ScissorStack.pushWorld(scissorWorld: any): boolean
	ScissorStack.calculateScissors(Core.camera, Tmp.m1:idt(), Tmp.r1:set(scissorWorld), scissorWorld)
	return ScissorStack.push(scissorWorld)
end

-- The port's.
function ScissorStack.isEmpty(): boolean
	return scissors.size == 0
end

function ScissorStack.peek(): any
	return scissors:peek()
end

-- Calculates a scissor rectangle in window coordinates from a Camera, a transformation Mat and an axis aligned Rect. The
-- rectangle will get transformed by the camera and transform matrices and is then projected to screen coordinates. Note
-- that only axis aligned rectangles will work with this method. Without a viewport, it is the screen.
function ScissorStack.calculateScissors(
	camera: any,
	batchTransform: Mat.Mat,
	area: any,
	scissor: any,
	viewportX: number?,
	viewportY: number?,
	viewportWidth: number?,
	viewportHeight: number?
)
	local x, y = viewportX or 0, viewportY or 0
	local width = viewportWidth or Core.graphics:getWidth()
	local height = viewportHeight or Core.graphics:getHeight()

	tmp:set(area.x, area.y)
	tmp:mul(batchTransform)
	camera:project(tmp, x, y, width, height)
	scissor.x = tmp.x
	scissor.y = tmp.y

	tmp:set(f32(area.x + area.width), f32(area.y + area.height))
	tmp:mul(batchTransform)
	camera:project(tmp, x, y, width, height)
	scissor.width = f32(tmp.x - scissor.x)
	scissor.height = f32(tmp.y - scissor.y)
end

-- The current viewport in window coordinates based on the currently applied scissor.
function ScissorStack.getViewport(): any
	if scissors.size == 0 then
		viewport:set(0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
	else
		viewport:set(scissors:peek())
	end
	return viewport
end

return ScissorStack
