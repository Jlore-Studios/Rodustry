--!strict
-- Rodustry: original file (GPL-3.0).
-- EnvRenderers against Java's by envrenderers.json (tools/extract/VectorsRenderers.java): what it asks of the assets,
-- and what each environment draws at sixteen times, over worlds and screens of many sizes.
local assert = require("../../assert")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EnvRenderers = require("../../../src/core/graphics/EnvRenderers")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local GameState = require("../../../src/core/core/GameState")
local Num = require("../../../src/core/java/Num")
local Sprites = require("../../../src/view/Sprites")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local drawn = require("../../drawn")
local frames = require("../../frames")
local json = require("../../../tools/json")
local keep = require("../../keep")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/envrenderers.json"))

return keep({ Core, Vars, Time }, {
	["each environment is drawn as Java draws it"] = function()
		Vars.init()
		Vars.state = GameState.new()
		local list = drawn.setupRenderer()
		Core.atlas = Sprites.atlas()
		local failures: { string } = {}
		local ok, err = pcall(function()
			local asked: { any }, textures: { [string]: any }, loaded: { () -> () } = {}, {}, {}
			local envs: { any } = {}
			Core.assets = {
				load = function(_self: any, name: string, type_: any, p: any?): any
					assert.equal(type_, Texture)
					local size = if name == "sprites/rays.png" then 512 else 128
					local texture = Texture.new(name, size, size)
					textures[name] = texture
					table.insert(
						asked,
						if p == nil
							then { name }
							else {
								name,
								p.minFilter.name,
								p.magFilter.name,
								p.wrapU.name,
								p.wrapV.name,
								p.genMipMaps,
							} :: { any }
					)
					local descriptor = { loaded = function(_texture: any) end }
					table.insert(loaded, function()
						descriptor.loaded(texture)
					end)
					return descriptor
				end,
				get = function(_self: any, name: string): any
					return textures[name]
				end,
			}
			Core.graphics = {
				getWidth = function()
					return 640
				end,
				getHeight = function()
					return 400
				end,
			}
			Vars.renderer.minScale = function()
				return vectors.minScale
			end
			Vars.renderer.addEnvRenderer = function(_self: any, mask: number, run: () -> ())
				table.insert(envs, { mask = mask, run = run })
			end

			EnvRenderers.init()
			for _, run in loaded do
				run()
			end
			assert.equal(asked, vectors.asked)
			for i, name in { "sprites/rays.png", "sprites/distortAlpha.png" } do
				assert.equal(textures[name]:getMagFilter().name, vectors.filters[i])
			end

			for f, want in vectors.frames do
				Vars.world = {
					unitWidth = function()
						return want.width * 8
					end,
					unitHeight = function()
						return want.height * 8
					end,
				}
				Time.time = f32(want.time)
				Vars.state.rules.fog = want.fog
				local camera = Core.camera
				camera.position:set(f32(want.camera[1]), f32(want.camera[2]))
				camera:resize(f32(want.camera[3]), f32(want.camera[4]))
				camera:update()
				for i, env in envs do
					assert.equal(env.mask, vectors.masks[i])
					local frame = frames.new(list)
					list:begin()
					Draw.reset()
					Draw.blend()
					Draw.z(0)
					Draw.proj(camera)
					env.run()
					-- How it leaves the batch.
					Fill.rect(10, 20, 30, 40)
					list:finish()
					local where = `frame {f}, environment {env.mask}`
					table.insert(failures, frames.difference(where, frames.events(frame), want.drawn[i]))
				end
			end
		end)
		drawn.teardownRenderer()
		assert.equal(ok, true, tostring(err))
		assert.equal(failures, {})
	end,
})
