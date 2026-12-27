--!strict
-- Rodustry: original file (GPL-3.0).
-- Fewer flakes, drops and splashes while a client is late (Weather.share, src/view/Sparing): those that are there are where they were, with
-- the color they had or less of it, and none comes or goes at once.
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local Load: any = require("../../src/view/Load")
local Sparing: any = require("../../src/view/Sparing")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local Weather: any = require("../../src/core/type/Weather")
local assert = require("../assert")
local drawn: any = require("../drawn")
local keep = require("../keep")

type Flake = { x: number, y: number, alpha: number }

local function setup(): any
	local list = drawn.setupRenderer()
	Vars.renderer.minScale = function()
		return 1.5
	end
	Core.graphics = {
		getWidth = function()
			return 911
		end,
		getHeight = function()
			return 416
		end,
	}
	Core.camera.position:set(200, 200)
	Core.camera.width, Core.camera.height = 600, 280
	Time.time = 500
	return list
end

-- What a kind of weather draws with a share of it, in order.
local function shown(list: any, kind: string, share: number?): { Flake }
	Weather.share = if share ~= nil
		then function()
			return share
		end
		else nil
	list:begin()
	list:setSort(true)
	-- drawRain takes the alpha that WeatherState.draw has set.
	Draw.color(Color.white)
	local white = Color.white
	if kind == "flakes" then
		local region = Core.atlas:find("circle")
		Weather.drawParticles(region, white, 2, 4, 900, 1, 1, 0.5, -0.3, 0.4, 1, 20, 60, 1, 5, false)
	else
		Weather.drawRain(8, 40, 5, 18, 900, 1, 0.75, white)
	end
	list:finish()
	local out = {}
	for i = 0, list.count - 1 do
		local x, y, color
		if list:kind(i) == list.SPRITE then
			x, y = list:rect(i)
			color = list:color(i)
		else
			x, y, color = list:corner(i, 0)
		end
		table.insert(out, { x = x, y = y, alpha = bit32.rshift(color, 24) })
	end
	return out
end

return keep({ Core, Load, Time, Vars, Weather }, {
	["all of it is as without a share, and less of it is the first ones, in their places"] = function()
		local list = setup()
		for _, kind in { "flakes", "rain" } do
			local all = shown(list, kind)
			assert.truthy(#all > 30, `{#all} of {kind}`)
			assert.equal(shown(list, kind, 1), all, kind)
			local before = #all
			for _, share in { 0.8, 0.5, Sparing.FEWEST } do
				local some = shown(list, kind, share)
				assert.truthy(#some < before and #some > #all * (share - 0.2), `{#some} of {#all} {kind} at {share}`)
				before = #some
				for n, flake in some do
					assert.equal({ flake.x, flake.y }, { all[n].x, all[n].y }, kind)
					assert.truthy(flake.alpha <= all[n].alpha, kind)
				end
				-- Most have all of their color.
				local whole = 0
				for n, flake in some do
					whole += if flake.alpha == all[n].alpha then 1 else 0
				end
				assert.truthy(whole >= #some - 12, `{whole} of {#some} {kind}`)
			end
		end
	end,

	["none comes or goes at once as the load goes up"] = function()
		local list = setup()
		for _, kind in { "flakes", "rain" } do
			local before = shown(list, kind, 1)
			-- By as much as a frame of a client that is late takes it (Load.UP).
			local step = (1 - Sparing.FEWEST) / Load.UP / 30
			for share = 1 - step, Sparing.FEWEST, -step do
				local now = shown(list, kind, share)
				for n, flake in before do
					local alpha = if now[n] ~= nil then now[n].alpha else 0
					-- A quarter of its color at the most, and the bits that are lost.
					assert.truthy(
						math.abs(flake.alpha - alpha) <= 64,
						`{kind} {n} at {share}: {flake.alpha} to {alpha}`
					)
				end
				before = now
			end
		end
	end,

	["the share goes by the load, and is all of it without"] = function()
		Load.level = 0
		assert.equal(Sparing.weather(), 1)
		Load.level = 0.5
		assert.near(Sparing.weather(), (1 + Sparing.FEWEST) / 2, 1e-9)
		Load.level = 1
		assert.near(Sparing.weather(), Sparing.FEWEST, 1e-9)
	end,
})
