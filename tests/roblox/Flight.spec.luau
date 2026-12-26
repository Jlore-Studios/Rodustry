--!strict
-- Rodustry: original file (GPL-3.0).
-- A core that lands or starts over a large map: its camera sees all of it at first, and a client can't draw all of that in a frame, let alone
-- in each of 160 (src/view/Overview). What it looks like is tools/sight's: land-wide and start-wide.
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Eye = require("../../tools/sight/Eye")
local Overview: any = require("../../src/view/Overview")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")

local SIDE = 180

-- As far up as a player can go. The eye's own look can go farther.
local function look(eye: any, core: any)
	eye:look(core.x, core.y, 1.5)
	Vars.renderer.minZoom = 1.5
	eye:step(2)
end

-- A base of walls and turrets all over a map, and how many turrets each frame drew: walls are kept as lists.
local function world(run: (eye: any, drawn: () -> number, core: any) -> ())
	local blocks: { any } = { { block = "core-shard", x = 90, y = 90 } }
	for x = 5, SIDE - 5, 5 do
		for y = 5, SIDE - 5, 5 do
			if math.abs(x - 90) > 5 or math.abs(y - 90) > 5 then
				table.insert(blocks, { block = if (x + y) % 10 == 0 then "copper-wall" else "duo", x = x, y = y })
			end
		end
	end
	local eye = Eye.new({
		width = 1000,
		height = 667,
		real = false,
		map = { width = SIDE, height = SIDE, floor = "stone", blocks = blocks },
		rules = { waveTimer = false, infiniteResources = false, canGameOver = false },
	})
	local ok, fault = xpcall(function()
		local renderer = Vars.renderer
		local count, duo, drawBlocks = 0, Vars.content:block("duo"), renderer.blocks.drawBlocks
		local drawBase = duo.drawBase
		function duo.drawBase(self: any, tile: any)
			count += 1
			drawBase(self, tile)
		end
		function renderer.blocks.drawBlocks(self: any)
			count = 0
			drawBlocks(self)
		end
		local core = Vars.world:tile(90, 90).build
		look(eye, core)
		run(eye, function(): number
			return count
		end, core)
	end, debug.traceback)
	eye:close()
	if not ok then
		error(fault, 0)
	end
end

local function fly(core: any, launching: boolean)
	local renderer = Vars.renderer
	renderer.launchAnimator, renderer.launching = core, launching
	renderer.landTime = core:launchDuration()
	core:beginLaunch(launching)
end

local function pixel(overview: any, x: number, y: number): { number }
	local pixmap = overview.texture:getTextureData():getPixmap()
	local pixels, at = pixmap:getPixels(), ((pixmap.height - 1 - y) * pixmap.width + x) * 4
	return { buffer.readu8(pixels, at), buffer.readu8(pixels, at + 1), buffer.readu8(pixels, at + 2) }
end

return {
	["no frame of a flight draws many more buildings than a player's widest view"] = function()
		world(function(eye, drawn, core)
			local usual = drawn()
			assert.truthy(usual > 30, tostring(usual))
			for _, launching in { false, true } do
				fly(core, launching)
				local most, least = 0, math.huge
				while Vars.renderer.landTime > 0 do
					-- Four ticks, as on a slow computer.
					eye:frame(4)
					most, least = math.max(most, drawn()), math.min(least, drawn())
				end
				-- The box has whole squares of the floor: up to 960 by 720 units for 667 by 445.
				assert.truthy(most <= usual * 3, `{most} in a frame, {usual} else`)
				-- From where the whole map is seen, none.
				assert.truthy(least <= 1, tostring(least))
				core:endLaunch()
				if launching then
					-- The next sector takes its time.
					eye:frame(1)
					assert.truthy(drawn() <= 1 and Vars.renderer.overview ~= nil)
				end
				look(eye, core)
				assert.equal({ Core.camera.detail, Vars.renderer.overview } :: any, {})
				assert.equal(drawn(), usual)
			end
		end)
	end,

	["what is drawn as ever grows by a side of squares in a frame, to all that is seen"] = function()
		world(function(eye, _, core)
			fly(core, false)
			local before = { 0, 0 }
			local grown = 0
			while Vars.renderer.landTime > 40 do
				eye:step(1)
				local detail = Core.camera.detail
				if detail == nil then
					break
				end
				local wide, high = math.round((detail.width + 2) / 240), math.round((detail.height + 2) / 240)
				if detail.width == 0 then
					wide, high = 0, 0
				end
				assert.truthy(
					(before[1] == 0 and wide <= 1 and high <= 1) or wide + high <= before[1] + before[2] + 1,
					`{before[1]} by {before[2]}, then {wide} by {high}`
				)
				grown += if wide + high > before[1] + before[2] then 1 else 0
				before = { wide, high }
			end
			assert.truthy(grown >= 3, tostring(grown))
			assert.equal(Core.camera.detail, nil)
		end)
	end,

	["the map's picture has the mean colors of the ground, of ores and of all buildings, walls too, and the darkness"] = function()
		world(function(_, _, _)
			local function has(name: string, r: number, g: number, b: number, square: boolean)
				local block = Vars.content:block(name)
				block.mapColor, block.hasColor, block.squareSprite = Color.new(r / 255, g / 255, b / 255), true, square
			end
			has("stone", 77, 77, 154, true)
			has("copper-wall", 220, 110, 55, true)
			has("boulder", 110, 110, 110, false)
			local tiles = Vars.world
			tiles:tile(81, 52):setOverlay(Vars.content:block("ore-copper"))
			tiles:tile(82, 52):setBlock(Vars.content:block("boulder"))
			local overview = Overview.new()
			overview:begin()
			-- Upstream's colors are 0.77 and 1.1 times the sprites'.
			assert.equal(pixel(overview, 83, 52), { 100, 100, 200 })
			assert.equal(pixel(overview, 80, 50), { 200, 100, 50 })
			assert.equal(pixel(overview, 82, 52), { 100, 100, 140 })
			local ore = pixel(overview, 81, 52)
			assert.truthy(ore[1] > 110 and ore[3] < 170, table.concat(ore, " "))
			-- The map ends in the dark.
			local edge = pixel(overview, 0, 52)
			assert.truthy(edge[1] < 40, table.concat(edge, " "))
			overview:finish(nil)
			assert.equal(overview.texture, nil)
		end)
	end,
}
