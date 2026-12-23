--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the game's flat world lies in Roblox's: a tile (8 world units) is 4 studs, the world's x is X, and its y is -Z,
-- so that north is up for a camera that looks down with its top toward -Z. A sprite's layer becomes a height (Y).
local Space = {}

Space.STUDS_PER_UNIT = 0.5

-- How far one level (Levels) is above the next, in studs.
Space.LEVEL_HEIGHT = 0.1

-- The camera looks straight down through the narrowest field of view Roblox has, from far above: as near to upstream's
-- orthographic camera as it gets.
Space.FIELD_OF_VIEW = 1

-- World units to studs: X and Z.
function Space.toStuds(x: number, y: number): (number, number)
	return x * Space.STUDS_PER_UNIT, -y * Space.STUDS_PER_UNIT
end

-- Studs to world units: x and y.
function Space.toWorld(studsX: number, studsZ: number): (number, number)
	return studsX / Space.STUDS_PER_UNIT, -studsZ / Space.STUDS_PER_UNIT
end

-- How high above the ground, in studs, the camera sees viewHeight world units from the screen's top to its bottom.
function Space.cameraHeight(viewHeight: number): number
	return viewHeight * Space.STUDS_PER_UNIT / 2 / math.tan(math.rad(Space.FIELD_OF_VIEW) / 2)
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
