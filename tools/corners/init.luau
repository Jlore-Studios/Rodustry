--!strict
-- Rodustry: original file (GPL-3.0).
-- Looks at the corners of everything that marks something in a world with lines (shapes.luau), in each stroke and angle, at zooms from 1.5 to 6, on
-- whole pixels and between them, beside what upstream's batch would show (look.luau). tests/roblox/Corners.spec.luau holds a part of it.
--
--   lune run tools/corners                       a line for each shape: pixels at its corners that miss something, or have it twice
--   lune run tools/corners Drawf.square ...      those whose names begin so
--   PART=1 lune run tools/corners                half of them, and PART=2 the other half, for two at a time
--   STILL=0.125 lune run tools/corners           as WorldView has it: a sprite may stay an eighth of a pixel off its place
--   BEFORE=1 lune run tools/corners              as it was when each part of a shape had a level of its own
--   PICTURES=1 lune run tools/corners            and the first corner of each into build/corners, upstream's on the left, the client's on the right
--
-- One that is seen through and has nine sides or more, a circle, has its corners twice: see SpriteFrame's COVERS.
local fs = require("@lune/fs")
local process: any = require("@lune/process")
local Look = require("@self/look") :: any
local paint = require("./sight/paint") :: any
local shapes = require("@self/shapes")
local sweep = require("@self/sweep")

local WAYS: sweep.Ways = {
	heaps = { 0, 12 },
	strokes = { 0.5, 1, 2, 3 },
	angles = { 0, 45, 17 },
	alphas = { 1, 0.5 },
	scales = { 1.5, 2.25, 4, 6 },
	sizes = { 4, 20 },
	offs = { 0, 0.37 },
}
-- How much of a pixel is a fault. A sprite that may stay an eighth of a pixel off takes as much from one on each side, and its size a bit more.
local STRICT, LOOSE = 0.13, 0.36

Look.together = process.env.BEFORE == nil
local part, still = tonumber(process.env.PART), tonumber(process.env.STILL) or 0
local look = Look.new(nil, still)
for index, shape in shapes do
	local wanted = #process.args == 0
	for _, name in process.args do
		wanted = wanted or string.sub(shape.name, 1, #name) == name
	end
	if not wanted or (part ~= nil and index % 2 + 1 ~= part) then
		continue
	end
	local found = sweep(look, shape, WAYS, if still == 0 then STRICT else LOOSE)
	print(
		string.format(
			"%-28s looks %4d  sprites %6d  holes %5d  doubles %5d  %s",
			shape.name,
			found.looks,
			found.sprites,
			found.holes,
			found.doubles,
			if found.where == "" then "" else string.format("%.2f of one: %s", found.worst, found.where)
		)
	)
	if process.env.PICTURES ~= nil then
		fs.writeDir("build/corners")
		look:draw({ width = 1600, height = 900, scale = 4, x = -150, y = 75 }, nil, function()
			shape.draw(0, 0, 8, 2, 17, 0.5)
		end)
		local java, own = look:picture(1400, 750, 96, 6)
		local name = string.gsub(shape.name, "%W+", "-")
		fs.writeFile(`build/corners/{name}.png`, paint.png(java, own))
	end
end
look:close()
