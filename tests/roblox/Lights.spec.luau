--!strict
-- Rodustry: original file (GPL-3.0).
-- How fine the picture of the lights is (roblox/client/render/Lights): as fine as it can be without taking longer than one with LightMap's own cells.
local assert = require("../assert")
local host = require("./host")

local function make(): any
	local world = host.new()
	world.services.AssetService = {}
	return world.load("roblox/client/render/Lights").new(1)
end

-- One frame that sees so much of the world, with so many lights of a radius in it. The size of its cells.
local function frame(lights: any, width: number, height: number, count: number, radius: number): number
	lights:begin(0, 0, width, height, 0)
	for i = 0, count - 1 do
		local x, y = (i % 10 + 0.5) / 10 * width, (i // 10 % 10 + 0.5) / 10 * height
		lights.map:glow(x, y, radius * 2, radius * 2, 0, 0xffffffff)
	end
	lights:mix({ r = 0, g = 0, b = 0, a = 0.7 })
	return lights.map.cell
end

return {
	["a few lights have finer cells than many, and none has coarser ones than the map's own"] = function()
		for _, case in
			{
				-- What is seen, the lights, the first picture's cells and those from then on.
				{ 152, 69, 2, 90, 8, 8 },
				{ 480, 270, 80, 60, 8, 8 },
				{ 1280, 720, 2, 90, 16, 8 },
				{ 1280, 720, 100, 60, 16, 16 },
				{ 1920, 1080, 2, 90, 32, 12 },
			}
		do
			local lights = make()
			local where = `{case[1]} by {case[2]}, {case[3]} lights`
			local first = frame(lights, case[1], case[2], case[3], case[4])
			local later = frame(lights, case[1], case[2], case[3], case[4])
			assert.equal({ first, later }, { case[5], case[6] }, where)
			for _ = 1, 5 do
				assert.equal(frame(lights, case[1], case[2], case[3], case[4]), later, `{where}: it stays`)
			end
		end
	end,

	["cells don't go to and fro as a light comes and goes"] = function()
		local lights = make()
		frame(lights, 1280, 720, 20, 60)
		-- It may settle once, and then a light more or less changes nothing.
		for count = 5, 100, 5 do
			frame(lights, 1280, 720, count, 60)
			local changes, last = 0, frame(lights, 1280, 720, count, 60)
			for i = 1, 12 do
				local cell = frame(lights, 1280, 720, count + i % 2, 60)
				changes += if cell ~= last then 1 else 0
				last = cell
			end
			assert.truthy(changes <= 1, `{count} lights: {changes}`)
		end
	end,

	["what comes into view is taken to be as full of lights"] = function()
		local lights = make()
		frame(lights, 480, 270, 80, 60)
		-- All of its 80 lights again, and as many in each part of the rest.
		assert.equal(frame(lights, 1280, 720, 100, 90), 16)
	end,
}
