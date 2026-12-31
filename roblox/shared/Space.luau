--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the game's flat world lies in Roblox's: a tile (8 world units) is 0.4 studs, the world's x is X, and its y is -Z,
-- so that north is up for a camera that looks down with its top toward -Z. A sprite's layer becomes a height (Y).
--
-- Roblox doesn't draw what is far from the camera, and how far that is goes by the player's graphics quality: at the
-- lowest, on a weak phone and in anyone's first half minute, it was between 400 and 500 studs in Studio (2026-12-23). So
-- the camera stays within 400 of all it sees, and the world is as small as that takes on the largest screens.
local Space = {}

Space.STUDS_PER_UNIT = 0.05

-- How far one level (Levels) is above the next, in studs. Decals and plain parts keep to their order at this height, half
-- clear ones too. A SurfaceGui, which characters have, can still show over a plain part one level higher, but not over a
-- Decal (tools/probe's Order, in Studio on 2026-12-24).
Space.LEVEL_HEIGHT = 0.03

-- The camera looks straight down from as high as it may, which is as near to upstream's orthographic camera as it gets,
-- and its field of view goes with the zoom. Roblox's narrowest is 1 degree: to see less than that, it comes down.
Space.HIGHEST = 400
Space.NARROWEST = 1

-- Roblox's widest field of view, in degrees, and nearly its largest part, in studs: more of the world than that can't be seen, and what
-- covers a wider view has to end short of its sides.
Space.WIDEST = 120
Space.LARGEST = 2040

-- How far aside of the world, in studs, what waits below it is out of the view of a camera that looks down: as wide as its view may be, 10,000 studs
-- farther down it sees 20,000 to each side.
Space.ASIDE = 100000

-- How many times as much of the world as can be seen a view has, in world units. 1 or less: all of it can be.
function Space.exceeds(viewWidth: number, viewHeight: number): number
	local tall = 2 * Space.HIGHEST * math.tan(math.rad(Space.WIDEST) / 2)
	return math.max(viewWidth / Space.LARGEST, viewHeight / math.min(tall, Space.LARGEST)) * Space.STUDS_PER_UNIT
end

-- World units to studs: X and Z.
function Space.toStuds(x: number, y: number): (number, number)
	return x * Space.STUDS_PER_UNIT, -y * Space.STUDS_PER_UNIT
end

-- Studs to world units: x and y.
function Space.toWorld(studsX: number, studsZ: number): (number, number)
	return studsX / Space.STUDS_PER_UNIT, -studsZ / Space.STUDS_PER_UNIT
end

-- How high above the ground, in studs, and through which field of view, in degrees, the camera sees viewHeight world units
-- from the screen's top to its bottom.
function Space.camera(viewHeight: number): (number, number)
	local half = viewHeight * Space.STUDS_PER_UNIT / 2
	local height = math.min(Space.HIGHEST, half / math.tan(math.rad(Space.NARROWEST) / 2))
	return height, math.deg(2 * math.atan(half / height))
end

-- The world position under a point on the screen, for a camera at (cameraX, cameraY) that sees viewWidth by viewHeight.
-- The point is from the screen's top left corner, as Roblox gives it.
function Space.screenToWorld(
	screenX: number,
	screenY: number,
	screenWidth: number,
	screenHeight: number,
	cameraX: number,
	cameraY: number,
	viewWidth: number,
	viewHeight: number
): (number, number)
	return cameraX + (screenX / screenWidth - 0.5) * viewWidth, cameraY - (screenY / screenHeight - 0.5) * viewHeight
end

return Space
