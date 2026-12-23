--!strict
-- Rodustry: original file (GPL-3.0).
-- Animation (src/core/arc/graphics/g2d/Animation.luau) against Java's, by animation.json (tools/extract/VectorsView.java):
-- every play mode through a run of times.
local assert = require("../../../../assert")
local Animation = require("../../../../../src/core/arc/graphics/g2d/Animation")
local json = require("../../../../../tools/json")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Num = require("../../../../../src/core/java/Num")
local Seq = require("../../../../../src/core/arc/struct/Seq")

local f32 = Num.f32
local PlayMode: any = Animation.PlayMode

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/animation.json"))

return {
	["every play mode shows Java's frames"] = function()
		assert.equal(#vectors, 18)
		for _, case in vectors do
			local name = `{case.mode} of {case.length}`
			local frames = {}
			for i = 1, case.length do
				frames[i] = i - 1
			end
			local animation = Animation.new(f32(case.frame), frames)
			assert.truthy(animation:getPlayMode() == PlayMode.normal)
			animation:setPlayMode(PlayMode[case.mode])
			Mathf.rand:setSeed(case.length)
			for i, step in case.steps do
				local time = f32(step[1])
				local frame = if step[2] == 2
					then animation:getKeyFrame(time)
					else animation:getKeyFrame(time, step[2] == 1)
				assert.equal(frame, step[3], `{name}, step {i}`)
				assert.equal(animation:isAnimationFinished(time), step[4], `{name}, step {i}: finished`)
			end
			assert.truthy(animation:getPlayMode() == PlayMode[case.mode], "looping doesn't change the mode")
			assert.equal(animation:getAnimationDuration(), f32(case.total), name)
			animation:setFrameDuration(f32(f32(case.frame) * f32(1.7)))
			assert.equal(animation:getFrameDuration(), f32(case["then"][1]), name)
			assert.equal(animation:getAnimationDuration(), f32(case["then"][2]), name)
		end
	end,

	["it takes a Seq and a mode"] = function()
		local animation = Animation.new(0.5, Seq.with("a", "b"), PlayMode.reversed)
		assert.equal(animation:getKeyFrames(), { "a", "b" })
		assert.equal(animation:getKeyFrame(0), "b")
		assert.equal(animation:getAnimationDuration(), 1)
	end,
}
