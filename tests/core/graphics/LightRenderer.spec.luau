--!strict
-- Rodustry: original file (GPL-3.0).
-- LightRenderer (src/core/graphics/LightRenderer.luau): when it takes lights, and the steps draw gives the host. What
-- each light draws is held to Java by Drawf.spec (light) and Fx.spec.
local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local LightRenderer = require("../../../src/core/graphics/LightRenderer")
local Num = require("../../../src/core/java/Num")
local Vars = require("../../../src/core/Vars")

return {
	["draw puts the lights between the buffer's steps, runnables before circles, and forgets them"] = function()
		local list = drawn.setupRenderer()
		local lights = Vars.renderer.lights
		list:begin()
		Draw.sort(true)
		lights:add(1, 2, 30, Color.red, 0.5)
		lights:add(1, 2, 0, Color.red, 0.5)
		lights:add(3, 4, Core.atlas:find("wide"), 45, Color.blue, 0.25)
		lights:add(function()
			Fill.crect(0, 0, 5, 5)
		end)
		lights:draw()
		Draw.sort(false)
		list:finish()

		local kinds = {}
		for i = 0, list.count - 1 do
			local command = drawn.command(list, i)
			table.insert(kinds, if type(command[2]) == "table" then command[2].name else command[2])
		end
		assert.equal({ list:rect(3) }, { 1, 2, 60, 60, 0 })
		assert.equal(kinds, { "lightBegin", "wide", "white", "circle-shadow", "lightEnd" })
		assert.equal(list:source(0).scaling, 4)
		assert.equal(list:source(4).ambient.a, 0.5)
		assert.equal(lights.lights.size, 0)
		assert.equal(lights.circleIndex, 0)
		drawn.teardownRenderer()
	end,

	["an opacity is a float before it is a byte of the color, as Java's parameter is"] = function()
		drawn.setupRenderer()
		local lights = Vars.renderer.lights
		-- Under 16 of 255 as a double. As a float it is the one that 16 of 255 is.
		local under = 16 / 255 - 1e-9
		lights:add(1, 2, 30, Color.red, under)
		assert.equal(lights.circles[1].color, Color.toFloatBits(1, 0, 0, Num.f32(under)))
		lights.circleIndex = 0
		drawn.teardownRenderer()
	end,

	["takes no lights when the rules, the ambient light or the renderer have them off"] = function()
		drawn.setupRenderer()
		local lights = Vars.renderer.lights
		local function added(): number
			lights:add(1, 2, 30, Color.red, 0.5)
			lights:line(1, 2, 3, 4, 5, Color.red, 1)
			local count = lights.circleIndex + lights.lights.size
			lights.circleIndex = 0
			lights.lights:clear()
			return count
		end
		assert.equal(added(), 2)
		Vars.state.rules.lighting = false
		assert.equal(added(), 0)
		Vars.state.rules.lighting = true
		Vars.renderer.drawLight = false
		assert.equal(added(), 0)
		Vars.renderer.drawLight = true
		Vars.state.rules.ambientLight.a = 0
		assert.equal(added(), 0)
		drawn.teardownRenderer()
	end,

	["a host says the least light there is, and the rules stay"] = function()
		local list = drawn.setupRenderer()
		local lights, rules = Vars.renderer.lights, Vars.state.rules
		-- How dark it is drawn, and whether lights are taken.
		local function dark(least: number, alpha: number): (number, boolean)
			LightRenderer.least = least
			rules.ambientLight.a = alpha
			list:begin()
			lights:draw()
			list:finish()
			local ambient = list:source(list.count - 1).ambient
			assert.equal(rules.ambientLight.a, alpha)
			return ambient.a, lights:enabled()
		end
		local ok, err = pcall(function()
			assert.equal({ dark(0, 0.75) }, { 0.75, true } :: any)
			assert.equal({ dark(0.5, 0.75) }, { 0.5, true } :: any)
			assert.equal({ dark(0.5, 0.25) }, { 0.25, true } :: any)
			assert.equal({ dark(1, 0.75) }, { 0, false } :: any)
		end)
		LightRenderer.least = 0
		drawn.teardownRenderer()
		assert.truthy(ok, tostring(err))
	end,

	["draw drops the lights when lights are off"] = function()
		local list = drawn.setupRenderer()
		local lights = Vars.renderer.lights
		lights:add(1, 2, 30, Color.red, 0.5)
		Vars.enableLight = false
		list:begin()
		lights:draw()
		list:finish()
		Vars.enableLight = true
		assert.equal(list.count, 0)
		assert.equal(lights.circleIndex, 0)
		drawn.teardownRenderer()
	end,
}
