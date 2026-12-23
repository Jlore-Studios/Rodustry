--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/Animation.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- An Animation stores a list of objects representing an animated sequence, e.g. for running or jumping. Each object in
-- the Animation is called a key frame, and multiple key frames make up the animation. A typical 2D animation is made
-- up of TextureRegions.
-- @author mzechner
--
-- The translation: Animation(float, Seq, PlayMode?) and Animation(float, T...) are one new, whose frames are a Seq or a
-- Luau array.
local JavaEnum = require("../../../java/JavaEnum")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Seq = require("../../struct/Seq")

local f32, imod, toInt = Num.f32, Num.imod, Num.toInt

-- Defines possible playback modes for an Animation.
local PlayMode = table.freeze({
	normal = JavaEnum.value("normal", 0),
	reversed = JavaEnum.value("reversed", 1),
	loop = JavaEnum.value("loop", 2),
	loopReversed = JavaEnum.value("loopReversed", 3),
	loopPingPong = JavaEnum.value("loopPingPong", 4),
	loopRandom = JavaEnum.value("loopRandom", 5),
})

local Animation = {}
Animation.__index = Animation

Animation.PlayMode = PlayMode

type Fields = {
	-- Length must not be modified without updating animationDuration. See setKeyFrames.
	keyFrames: { any },
	frameDuration: number,
	animationDuration: number,
	lastFrameNumber: number,
	lastStateTime: number,
	playMode: any,
}
export type Animation = typeof(setmetatable({} :: Fields, Animation))

-- Stores the frame duration, the time between frames in seconds, and the key frames.
function Animation.new(frameDuration: number, keyFrames: any, playMode: any?): Animation
	local self = setmetatable(
		{
			keyFrames = {},
			frameDuration = frameDuration,
			animationDuration = 0,
			lastFrameNumber = 0,
			lastStateTime = 0,
			playMode = playMode or PlayMode.normal,
		} :: Fields,
		Animation
	)
	self:setKeyFrames(if Seq.instanceOf(keyFrames) then keyFrames:toArray() else keyFrames)
	return self
end

-- Returns a frame based on the so called state time. This is the amount of seconds an object has spent in the state
-- this Animation instance represents, e.g. running, jumping and so on. looping says whether the animation is looping or
-- not; without it, the mode set by setPlayMode does.
function Animation.getKeyFrame(self: Animation, stateTime: number, looping: boolean?): any
	if looping == nil then
		return self.keyFrames[self:getKeyFrameIndex(stateTime) + 1]
	end
	-- we set the play mode by overriding the previous mode based on looping parameter value
	local oldPlayMode = self.playMode
	if looping and (oldPlayMode == PlayMode.normal or oldPlayMode == PlayMode.reversed) then
		if oldPlayMode == PlayMode.normal then
			self.playMode = PlayMode.loop
		else
			self.playMode = PlayMode.loopReversed
		end
	elseif not looping and not (oldPlayMode == PlayMode.normal or oldPlayMode == PlayMode.reversed) then
		if oldPlayMode == PlayMode.loopReversed then
			self.playMode = PlayMode.reversed
		else
			self.playMode = PlayMode.loop
		end
	end

	local frame = self:getKeyFrame(stateTime)
	self.playMode = oldPlayMode
	return frame
end

-- Returns the current frame number.
function Animation.getKeyFrameIndex(self: Animation, stateTime: number): number
	local length = #self.keyFrames
	if length == 1 then
		return 0
	end

	local frameNumber = toInt(f32(stateTime / self.frameDuration))
	local playMode = self.playMode
	if playMode == PlayMode.normal then
		frameNumber = math.min(length - 1, frameNumber)
	elseif playMode == PlayMode.loop then
		frameNumber = imod(frameNumber, length)
	elseif playMode == PlayMode.loopPingPong then
		frameNumber = imod(frameNumber, (length * 2) - 2)
		if frameNumber >= length then
			frameNumber = length - 2 - (frameNumber - length)
		end
	elseif playMode == PlayMode.loopRandom then
		local lastFrameNumber = toInt(f32(self.lastStateTime / self.frameDuration))
		if lastFrameNumber ~= frameNumber then
			frameNumber = Mathf.randomInt(length - 1)
		else
			frameNumber = self.lastFrameNumber
		end
	elseif playMode == PlayMode.reversed then
		frameNumber = math.max(length - frameNumber - 1, 0)
	elseif playMode == PlayMode.loopReversed then
		frameNumber = imod(frameNumber, length)
		frameNumber = length - frameNumber - 1
	end

	self.lastFrameNumber = frameNumber
	self.lastStateTime = stateTime

	return frameNumber
end

-- Returns the array where all the frames of the animation are stored.
function Animation.getKeyFrames(self: Animation): { any }
	return self.keyFrames
end

function Animation.setKeyFrames(self: Animation, keyFrames: { any })
	self.keyFrames = keyFrames
	self.animationDuration = f32(#keyFrames * self.frameDuration)
end

-- Returns the animation play mode.
function Animation.getPlayMode(self: Animation): any
	return self.playMode
end

-- Sets the animation play mode.
function Animation.setPlayMode(self: Animation, playMode: any)
	self.playMode = playMode
end

-- Whether the animation would be finished if played without looping (PlayMode.normal), given the state time.
function Animation.isAnimationFinished(self: Animation, stateTime: number): boolean
	local frameNumber = toInt(f32(stateTime / self.frameDuration))
	return #self.keyFrames - 1 < frameNumber
end

-- The duration of a frame in seconds.
function Animation.getFrameDuration(self: Animation): number
	return self.frameDuration
end

-- Sets duration a frame will be displayed, in seconds.
function Animation.setFrameDuration(self: Animation, frameDuration: number)
	self.frameDuration = frameDuration
	self.animationDuration = f32(#self.keyFrames * frameDuration)
end

-- The duration of the entire animation, number of frames times frame duration, in seconds.
function Animation.getAnimationDuration(self: Animation): number
	return self.animationDuration
end

return Animation
