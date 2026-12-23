--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's rounds: a survival map of its own on Serpulo, with the enemies' ground spawn in the far corner. The
-- game's maps come once the API loads them (docs/API.md, "To come").

local SIZE = 150
-- Where the core is. The map's other parts are placed from here.
local CORE = 34

type Patch = { x: number, y: number, size: number, overlay: string?, floor: string? }

-- From the core outwards: what a player builds with first is nearest.
local PATCHES: { Patch } = {
	{ x = 12, y = 2, size = 6, overlay = "ore-copper" },
	{ x = -4, y = 13, size = 6, overlay = "ore-lead" },
	{ x = -16, y = -6, size = 7, floor = "sand-floor" },
	{ x = 6, y = -16, size = 8, overlay = "ore-coal" },
	{ x = -18, y = 10, size = 8, overlay = "ore-scrap" },
	{ x = 26, y = 16, size = 8, overlay = "ore-titanium" },
	{ x = 14, y = 26, size = 7, overlay = "ore-copper" },
	{ x = 30, y = -14, size = 7, overlay = "ore-lead" },
	{ x = -14, y = 30, size = 8, floor = "sand-floor" },
	{ x = 44, y = 40, size = 8, overlay = "ore-titanium" },
	{ x = 56, y = 20, size = 6, overlay = "ore-thorium" },
	{ x = -8, y = 52, size = 9, floor = "deep-water" },
	{ x = 52, y = -10, size = 9, floor = "deep-water" },
}

-- Walls of rock, each a rectangle, that leave the enemies a few ways to the core.
local ROCKS = {
	{ x = 62, y = 24, x2 = 66, y2 = 74 },
	{ x = 24, y = 70, x2 = 52, y2 = 74 },
	{ x = 84, y = 70, x2 = 116, y2 = 74 },
	{ x = 90, y = 92, x2 = 94, y2 = 130 },
	{ x = 108, y = 34, x2 = 112, y2 = 58 },
}

-- The world of a round, and its map's name.
local function rounds(round: number): (any, string)
	local ground: { any } = {
		{ x = SIZE - 16, y = SIZE - 16, overlay = "spawn" },
	}
	for _, patch in PATCHES do
		local x, y, half = CORE + patch.x, CORE + patch.y, patch.size // 2
		-- An octagon: a square and what sticks out on its four sides.
		for _, shape in { { half, half - 2 }, { half - 1, half - 1 }, { half - 2, half } } do
			table.insert(ground, {
				x = x - shape[1],
				y = y - shape[2],
				x2 = x + shape[1],
				y2 = y + shape[2],
				overlay = patch.overlay,
				floor = patch.floor,
			})
		end
	end
	local blocks: { any } = { { block = "core-shard", x = CORE, y = CORE } }
	for _, rock in ROCKS do
		for x = rock.x, rock.x2 do
			for y = rock.y, rock.y2 do
				table.insert(blocks, { block = "stone-wall", x = x, y = y, team = "derelict" })
			end
		end
	end
	local options = {
		map = { width = SIZE, height = SIZE, floor = "stone", ground = ground, blocks = blocks },
		mode = "survival",
		rules = { loadout = { copper = 500, lead = 200 } },
		planets = { "serpulo" },
		-- Each round is another game on the same map.
		seed = round,
	}
	return options, "Ridges"
end

return rounds
