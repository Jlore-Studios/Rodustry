--!strict
-- Rodustry: original file (GPL-3.0).
-- What a renderer's backend does: it makes sprites and changes them, and knows nothing of the game. SpriteFrame keeps
-- the sprites and tells it only what changed. PartBackend is the one there is; another (one of ImageLabels, say) can
-- take its place.
--
-- Positions are world units, with y up, and a level says what is in front: a higher one covers a lower one. Rotation is
-- in degrees, counterclockwise. Colors are 0 to 1.
local Backend = {}

-- What a sprite shows: an image, or the part of one between texture coordinates (from the top left, 0 to 1), a plain
-- rectangle, or a plain right triangle (Shapes.RightTriangle).
export type Look = {
	kind: "image" | "rect" | "triangle",
	-- The sprite's name in the manifest, for an image.
	image: string?,
	u: number,
	v: number,
	u2: number,
	v2: number,
}

-- A backend's own handle for a sprite.
export type Sprite = any

export type Backend = {
	-- A new sprite, not shown until it is moved.
	create: (self: any, look: Look) -> Sprite,
	setSize: (self: any, sprite: Sprite, width: number, height: number) -> (),
	setFlip: (self: any, sprite: Sprite, flipX: boolean, flipY: boolean) -> (),
	setColor: (self: any, sprite: Sprite, red: number, green: number, blue: number, alpha: number) -> (),
	-- Moves count sprites at once. placements holds x, y, level and rotation for each in turn.
	move: (self: any, sprites: { Sprite }, placements: { number }, count: number) -> (),
	-- Takes a sprite off the screen. Moving it brings it back.
	hide: (self: any, sprite: Sprite) -> (),
	destroy: (self: any, sprite: Sprite) -> (),
}

return table.freeze(Backend)
