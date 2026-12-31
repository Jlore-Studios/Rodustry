--!strict
-- Rodustry: original file (GPL-3.0).
-- What a renderer's backend does: it makes sprites and changes them, and knows nothing of the game. SpriteFrame keeps
-- the sprites and tells it only what changed. PartBackend shows them in the world, ScreenBackend on the screen.
--
-- Positions are world units, with y up, and a level says what is in front: a higher one covers a lower one. Rotation is
-- in degrees, counterclockwise. Colors are 0 to 1.
local Backend = {}

-- What a sprite shows: an image, or the part of one between texture coordinates (from the top left, 0 to 1), a plain
-- rectangle, a plain right triangle (Shapes.RightTriangle), or a character of a font.
export type Look = {
	kind: "image" | "rect" | "triangle" | "glyph",
	-- The sprite's name in the manifest, for an image.
	image: string?,
	-- Or an image made as the game runs (Images): Roblox's EditableImage. On the screen also a table of its Size and its
	-- content, a Content that can no longer be edited (Charts).
	object: any?,
	-- Or a scene (Scene, Background): a GuiObject, which isn't the sprite's own.
	scene: any?,
	u: number,
	v: number,
	u2: number,
	v2: number,
	-- Whether the image repeats without end, and each sprite is told which part of that it shows (setPart).
	repeats: boolean?,
	-- Whether the image is a sheet (src/view/Bursts), and each sprite is told which part of it it shows (setPart).
	cells: boolean?,
	-- Of a nine patch: how far from the left, the top, the right and the bottom of the image its middle begins, in images. Each sprite is told how wide
	-- all of the image would be with its corners as large as they are (setPart's u). Only of a backend with slices.
	slice: { number }?,
	-- Whether each sprite is told which part of the image it shows (setPart), since that changes from frame to frame. Only of a backend with setLook.
	cuts: boolean?,
	-- Whether a plain rectangle's color runs evenly to another at its right edge, which each sprite is told (setPart). Only of a backend with runs.
	runs: boolean?,
	-- A glyph's: its character, and what its font's page notes (HostFonts): the face the host gave and how it's drawn.
	code: number?,
	font: any?,
	-- Or several of its characters in place of code, a text that is one sprite, and the font's page. Only of a backend with setText.
	text: string?,
	page: any?,
}

-- A backend's own handle for a sprite.
export type Sprite = any

export type Backend = {
	-- A new sprite, not shown until it is moved.
	create: (self: any, look: Look) -> Sprite,
	setSize: (self: any, sprite: Sprite, width: number, height: number) -> (),
	setFlip: (self: any, sprite: Sprite, flipX: boolean, flipY: boolean) -> (),
	-- Of a look that repeats, or that has cells or cuts: what it shows between its left and right edge and its top and bottom one, in images, from the
	-- top left of one. The left and the top are from 0 to 1. Of a look that runs: the color at the right edge, red in the lowest 8 bits, then green
	-- and blue, its alpha, and nothing more.
	setPart: (self: any, sprite: Sprite, u: number, v: number, u2: number, v2: number) -> (),
	setColor: (self: any, sprite: Sprite, red: number, green: number, blue: number, alpha: number) -> (),
	-- Has a sprite of an image show another, where it is and as large and as colored as it is. False if it can't.
	setLook: ((self: any, sprite: Sprite, look: Look) -> boolean)?,
	-- Whether it can, for one that is told later (LaidDown).
	mayLook: ((self: any, sprite: Sprite, look: Look) -> boolean)?,
	-- Has a sprite of a text show another one.
	setText: ((self: any, sprite: Sprite, text: string) -> ())?,
	-- Whether it can show a look that runs.
	runs: boolean?,
	-- Whether it can show a look with a slice.
	slices: boolean?,
	-- Moves count sprites at once. placements holds x, y, level and rotation for each in turn.
	-- A backend with hideAll takes the first `hides` of `hidden` off the screen, too.
	move: (
		self: any,
		sprites: { Sprite },
		placements: { number },
		count: number,
		hidden: { Sprite }?,
		hides: number?
	) -> (),
	-- Takes a sprite off the screen. Moving it brings it back.
	hide: (self: any, sprite: Sprite) -> (),
	-- The same for the first count of these at once, if that is cheaper.
	hideAll: ((self: any, sprites: { Sprite }, count: number) -> ())?,
	destroy: (self: any, sprite: Sprite) -> (),
	-- In place of destroy, where others are likely to be made soon: a backend with this may make them of it.
	spare: ((self: any, sprite: Sprite) -> ())?,
	-- Whether one waits that a new sprite of an image would be made of, and no other has to be made for that.
	waits: ((self: any) -> boolean)?,
	-- How much of a sprite that isn't turned is cut off at its left, bottom, right and top, each from 0 to 1. A backend
	-- without this shows a sprite at a scissor's edge whole, if its middle is inside.
	setCut: ((self: any, sprite: Sprite, left: number, bottom: number, right: number, top: number) -> ())?,
	-- Several images and plain rectangles that move as one: a group is a sprite that move and hide take, too. A backend without
	-- these moves each by itself. What is in it has numbers from 1, and a higher one covers a lower one.
	createGroup: ((self: any) -> Sprite)?,
	-- The size of the box that all of it is in, and how many there are.
	sizeGroup: ((self: any, group: Sprite, width: number, height: number, count: number) -> ())?,
	-- What the nth shows, with x and y from the box's middle.
	setInGroup: ((
		self: any,
		group: Sprite,
		n: number,
		look: Look,
		x: number,
		y: number,
		rotation: number,
		width: number,
		height: number,
		flipX: boolean,
		flipY: boolean
	) -> ())?,
	-- Its color, red in the lowest 8 bits, then green and blue.
	colorInGroup: ((self: any, group: Sprite, n: number, color: number, alpha: number) -> ())?,
	-- One that is done with, which may be the next group.
	dropGroup: ((self: any, group: Sprite) -> ())?,
	-- The frame has been told.
	finish: ((self: any) -> ())?,
}

return table.freeze(Backend)
