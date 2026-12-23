--!strict
-- Rodustry: original file (GPL-3.0).
-- ParticleRenderer against Java's by particles.json (tools/extract/VectorsRenderers.java): three runs of particles from
-- the same seeds, the last with more than fit, by every bit of every dot drawn (a hash of them, and the first six).
local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local Core: any = require("../../../src/core/arc/Core")
local GameState = require("../../../src/core/core/GameState")
local Num = require("../../../src/core/java/Num")
local ParticleRenderer = require("../../../src/core/graphics/ParticleRenderer")
local Rand = require("../../../src/core/arc/math/Rand")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local drawn = require("../../drawn")
local json = require("../../../tools/json")
local keep = require("../../keep")

local f32 = Num.f32

local runs: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/particles.json"))

return keep({ Core, Vars, Time }, {
	["particles move, shrink and go as Java's do"] = function()
		Vars.init()
		Vars.state = GameState.new()
		local list = drawn.setup()
		Core.graphics = {
			getWidth = function()
				return 640
			end,
		}
		local camera, color = Core.camera, Color.new()
		for r, run in runs do
			local rand = Rand.new(89 + r)
			local particles = ParticleRenderer.new()
			local many = r == 3
			for f, want in run do
				camera.position:set(rand:random(0, 400), rand:random(0, 400))
				camera:resize(rand:random(100, 300), rand:random(100, 300))
				Time.delta = if r == 2 then rand:random(0, 30) else 1
				Vars.state:set(if (f - 1) % 9 == 7 then GameState.State.paused else GameState.State.playing)
				local spread = if many then 100 else 240
				for _ = 1, if many then 26000 else (f - 1) % 5 do
					local x = f32(camera.position.x + rand:range(spread))
					local y = f32(camera.position.y + rand:range(spread))
					local lifetime = if r == 1 then rand:randomInt(1, 40) else rand:random(1, if many then 200 else 40)
					local vx, vy = rand:range(3), rand:range(3)
					local from, to = rand:random(0, 20), rand:random(0, 20)
					particles:add(x, y, lifetime, vx, vy, from, to, color:rgba8888(rand:nextInt()):toFloatBits())
				end
				list:begin()
				particles:updateAndRender()
				list:finish()

				local where = `run {r}, frame {f}`
				assert.equal(list.count, 1, where)
				local step = list:source(0)
				assert.equal(step.name, "points")
				assert.equal(particles:count(), want[1], where)
				-- Java makes no call to draw none.
				assert.equal(if step.count == 0 then -1 else step.count, want[2], where)
				local sum, some = 0, {}
				for i = 0, step.count * 4 - 1 do
					local bits = buffer.readu32(step.vertices, i * 4)
					sum = (sum * 31 + bits) % 4294967296
					if i < 24 then
						some[i + 1] = bits
					end
				end
				assert.equal(some, want[5], where)
				assert.equal(sum, want[3], where)
				if want[2] ~= -1 then
					assert.equal(step.scaling, f32(want[4]), where)
				end
			end
		end
	end,
})
