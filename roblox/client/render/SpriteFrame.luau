--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows a draw list (src/view/DrawList) through a backend. A draw list says what one frame draws, from nothing; a
-- backend's sprites stay until they are changed. So each frame, every command takes a sprite of its look that an
-- earlier frame made, and the backend hears only of what differs from that frame.
--
-- What it can't show the way upstream's shader does:
--   - A mix color turns the tint toward it, where upstream turns the pixel toward it. With white images (whites), the
--     sprite has one of its own over it, in that color.
--   - Of the shaders for single sprites, only the ones for units and blocks being made show, as an average of what they
--     do (shaded). They need the white images too.
--   - The nine quads of a nine patch are one sprite where the backend has those (sliced).
--   - The letters of a text are one sprite where the backend has those and sets them as wide as the game does (written). So
--     a letter in it can be a pixel or so from its place.
--   - Additive blending draws as normal blending.
--   - A quad's four colors become their average, but quads that make a disc, one color in the middle and another at the
--     edge (Fill.light), are one (discs), and on the screen a rectangle's color runs from one side to the other where
--     that's what the four say. A quad of a texture that isn't quite a rectangle, as a tree that sways, shows
--     it on the nearest one, and any other shows no texture.
--   - A turned image at a scissor's edge isn't cut: it shows if its middle is inside.
--   - Without lights (Options), lights don't light: the dark is one rectangle in lightEnd's ambient color.
--   - A buffer as large as the screen isn't one: what is drawn into it shows at once, as faint as the shader that would
--     have shown it makes it (fades). With an edge around it (edges), its plain shapes are as one (Shields).
--   - A stencil cuts to the box around its mask, whatever the mask's shape, as a scissor does.
--   - A texture that repeats, and is asked for with more or less than one of it, is one image that repeats, and each sprite
--     hears which part of that it shows. Where it is upside down or mirrored, each image is upright, in its place. One
--     that repeats mirrored (mirroredRepeat) repeats plainly, so its edges show.
--   - The steps it doesn't know (blit, points, meshes, bloom) go to onStep, which a renderer may handle.
--
-- A list that is kept (a "list" step) has a SpriteFrame of its own, which is shown once and then left alone until the
-- step gives another table or its level changes. What isn't on the screen of it is made too: the camera moves. But one
-- whose step names no place in the world (spot), as the menu's background, is cut to what is seen, and stays.
local Backend = require("./Backend")
local Herd = require("./Herd")
local LaidDown = require("./LaidDown")
local Levels = require("./Levels")
local Shapes = require("./Shapes")
local Shields = require("./Shields")
local Standing = require("./Standing")

local SpriteFrame = {}
SpriteFrame.__index = SpriteFrame

-- How many steps to take between two calls of rest, and between two places to wait where a picture is worked out in slices (LaidDown).
local REST, WAITS = 2048, 32

-- A sprite, and what the backend was last told about it.
type Slot = {
	sprite: Backend.Sprite,
	-- What it shows: its pool's, but for one that came with the others of the image before (follow).
	look: Backend.Look,
	shown: boolean,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number,
	cutLeft: number,
	cutBottom: number,
	cutRight: number,
	cutTop: number,
	-- Whether any of those four isn't 0.
	isCut: boolean,
	-- What it shows of an image that repeats, or of a sheet.
	part: { number }?,
	-- The same, as the region of a sheet's cell that a file had (showFile), if it is known.
	cell: any?,
	-- Its place in its pool, and the next one of its size, both as sizesOf last wrote them down.
	at: number?,
	same: Slot?,
	-- The cell of the world it is filed under in its pool's places, those, and the next one there.
	square: number?,
	places: { [number]: Slot }?,
	beside: Slot?,
}

-- What a quad on a font's page shows, as HostFonts.find says it: a character's code, or the region of an image.
export type Find = (texture: any, u: number, v: number, u2: number, v2: number) -> (number?, any)

export type Options = {
	-- Without it, a font's page is a texture like any other.
	find: Find?,
	-- The width of the levels' cells, in the list's units.
	cell: number?,
	-- How far before 0 a cell starts (Levels.new).
	shift: number?,
	-- The first layer that isn't on the ground: images below it lie on each other by the hundred (Levels.FINE).
	ground: number?,
	-- The part of a texture that has something on it, if a packer cut the rest off: left, top, right and bottom, as
	-- texture coordinates. A sprite of just that part shows the whole image, which is cheaper than a part of one.
	cropped: ((texture: any) -> (number?, number?, number?, number?))?,
	-- What frame buffers and pixels made as the game runs are drawn into. Without it, a buffer isn't drawn.
	images: Images?,
	-- What bakes the floor's chunks. Without it, they are kept as any list is.
	floors: Floors?,
	-- What bakes them where a list shows the floor through a transform, as the map editor does on the screen.
	charts: Charts?,
	-- What bakes other lists that are kept on the screen: the editor's buildings, and the menu.
	sheets: Sheets?,
	-- What draws the lights in the dark.
	lights: Lights?,
	-- What shows a board (src/view/Board.luau), made with what a region looks like on the screen (SpriteFrame.resolve).
	boards: ((resolve: any) -> Boards)?,
	-- Lets a frame of Roblox's go by if this one has gone on for long (Breaks): a large map's shadows are 100,000 steps.
	rest: (() -> ())?,
	-- What shows the planets. Only a screen's backend has a place for it.
	scenes: Scenes?,
	-- What shows the planet behind a map, which is drawn into a buffer.
	background: Background?,
	-- How much of the alpha of what is drawn into a buffer as large as the screen each shader leaves.
	fades: { [any]: number }?,
	-- The texture that shows a sprite in a skin, by the skin's id, or nil for the sprite's own.
	skinned: ((texture: any, skin: string) -> any?)?,
	-- The color of a name in a name style, by the style's id, in place of the player's (red in the lowest 8 bits, then
	-- green and blue), or nil for the player's own.
	nameColor: ((nameStyle: string) -> number?)?,
	-- How wide the edge is that a shader draws around that, in the screen's pixels.
	edges: { [any]: number }?,
	-- The images of discs whose color changes toward the edge.
	discs: Discs?,
	-- The atlas's region of a white disc, for a ring that is still a dot.
	circle: (() -> any?)?,
	-- Images' white shapes, for mix colors.
	whites: Whites?,
	-- How far off its place, in the screen's pixels, a sprite may stay before it is told: STILL if it's left out.
	still: number?,
	-- How many sprites the kept lists that left the screen may have together, or as many as those on it, if that is more:
	-- past that, those that left first go. Without it, only time takes them (keep).
	waiting: number?,
	-- Has the kept lists that stand somewhere in the world (their spot's name) be put there by and by (Standing): all that is seen at once, and
	-- in each frame at most so many of the sprites that aren't yet, but for the first frame. Without it they come and go as a whole.
	ahead: number?,
	-- What shows the lists that stand there, and have stood for a while, as an image each (Plates). It can be put there and taken away while the
	-- game runs, by the field plates.
	plates: Plates?,
	-- Has each sprite of an image be the one that was nearest to its place in the last frame, up to so many units away (nearest), and not the one that
	-- was as far down the list: the items on belts are drawn by where they are, so with each step of one the others change places. A
	-- part that goes far costs Roblox several times what one does that goes a little way. The cells of a sheet stay as they are in the list: their units
	-- are in one order from frame to frame, and nearly all go a little way anyway.
	near: number?,
	-- Whether plain shapes that are drawn one after another and are near each other, as the sides of a box, lie on one level, or on as few as their
	-- colors need (piece). For a camera that sees what lies higher further out: else a box is open at its corners.
	together: boolean?,
}

-- Whites.luau's side of this.
export type Whites = {
	get: (self: any, name: string, u: number, v: number, u2: number, v2: number) -> (any?, { number }?),
}

-- Discs.luau's side of this.
export type Discs = {
	get: (self: any, name: "rim" | "core") -> any?,
}

-- Background.luau's side of this.
export type Background = {
	begin: (self: any, buffer: any) -> boolean,
	step: (self: any, source: any) -> (),
	find: (self: any, texture: any) -> any,
}

-- Scene.luau's side of this: a step of the planets, for a box in the list's units, gives what to show once the last is in.
export type Scenes = {
	step: (self: any, source: any, left: number, bottom: number, width: number, height: number) -> any,
}

-- Images.luau's side of this.
export type Images = {
	-- What to do with what is drawn into a buffer: "draw" it (with draw and finish), "screen", show it, or "skip" it.
	-- projection is the one that was set before it, as Mat.val holds it.
	begin: (self: any, buffer: any, clear: any?, projection: { number }?) -> "draw" | "screen" | "skip",
	-- Whether it is as large as the screen, for which it says "screen".
	isScreen: (self: any, buffer: any) -> boolean,
	-- A command between them, of any kind.
	draw: (self: any, list: any, index: number) -> (),
	finish: (self: any, buffer: any) -> (),
	-- The image of a texture that has one, whether it covers the map however little of it a sprite asks for, and whether
	-- such a one is black whatever color it is drawn in.
	find: (self: any, texture: any, pixmap: any?) -> (any?, boolean?, boolean?),
}

-- Lights.luau's side of this.
export type Lights = {
	-- Starts on what a box of the world has, and so far beside it. False if it stays as it was.
	begin: (self: any, left: number, bottom: number, right: number, top: number, beside: number) -> boolean,
	draw: (self: any, list: any, index: number) -> (),
	-- All of them are there. What is shown stays as it was until finish.
	mix: (self: any, ambient: any) -> (),
	-- later: with what else is laid down then.
	finish: (self: any, later: LaidDown.LaidDown?) -> (),
	-- The image of the dark with the lights in it, and where it goes: its middle, its width and its height.
	shown: (self: any) -> (any?, number, number, number, number),
}

-- Charts.luau's side of this: a step that draws a chunk's layer, through a transform, in a box of the list's units. False
-- if the step's list is to be shown. Otherwise there may be an image to show, and where: its middle and its size.
export type Charts = {
	see: (
		self: any,
		step: any,
		transform: { number },
		box: { number }
	) -> (boolean, any?, number, number, number, number, any?),
}

-- Sheets.luau's side of this: a step that has a sheet, through a transform, in a box of the list's units. False if its
-- list is to be shown. Otherwise the images to show, side by side, each with its middle and its size after it.
export type Sheets = {
	see: (self: any, step: any, transform: { number }, box: { number }) -> (boolean, { any }),
}

-- BoardParts.luau's side of this.
export type Boards = {
	-- The box is what is seen, and pixels how many of the screen's go to a unit.
	see: (
		self: any,
		step: any,
		level: number,
		left: number?,
		bottom: number?,
		right: number?,
		top: number?,
		pixels: number?
	) -> (),
	finish: (self: any) -> (),
	destroy: (self: any) -> (),
}

-- Floors.luau's side of this.
export type Floors = {
	-- Shows a chunk's layer at a level. False if it can't, and the list is to be kept.
	see: (self: any, step: any, level: number) -> boolean,
}

-- Plates.luau's side of this: a list that stands there was shown in this frame.
export type Plates = {
	see: (self: any, standing: Standing.Standing) -> (),
}

-- What a texture shows between texture coordinates: the pool, or nothing for a space, and how the sprite grows from the
-- part to the whole image: by how much of its size its center moves, and how many times as large it is.
type Shown = {
	u: number,
	v: number,
	u2: number,
	v2: number,
	pool: Pool?,
	grown: boolean,
	moveX: number,
	moveY: number,
	growX: number,
	growY: number,
	-- Of a grown one, the image and the part of it that is asked for: a quad shows no more.
	image: string?,
	at: { number }?,
	-- Its darkest and lightest red, green and blue, once its white image is there and if they are near each other (Whites).
	range: { number }?,
	-- Whether it is the one for all further parts of a texture that is cut in many ways (PARTS): then it is told anew for each.
	sliding: boolean?,
	-- Another whose key is the same.
	next: Shown?,
}

-- What a sprite of a texture shows, by its own texture coordinates: one of a kind that has nothing more to ask. Its pool,
-- whether the coordinates run backwards, and what Shown says of how it grows.
type Quick = {
	u: number,
	v: number,
	u2: number,
	v2: number,
	pool: Pool,
	image: boolean,
	-- Whether the texture is a sheet, all of whose cells this is for.
	cells: boolean,
	backX: boolean,
	backY: boolean,
	grown: boolean,
	moveX: number,
	moveY: number,
	growX: number,
	growY: number,
	-- What it is, for its white image.
	shown: Shown,
	next: Quick?,
}

-- The same of a quad of a texture, by the texture coordinates of its first corner and the third.
type Printed = {
	u: number,
	v: number,
	u2: number,
	v2: number,
	pool: Pool,
	image: boolean,
}

-- A list that is kept: the step it was last shown for, and where.
type Kept = {
	frame: any,
	-- What has its sprites, if it is put there by and by.
	standing: Standing.Standing?,
	step: any,
	base: number,
	top: number,
	transform: { number }?,
	-- What was seen of it, if it is cut to that.
	box: { number }?,
	-- The scissor it was cut to.
	clip: { number }?,
	seen: number,
	hidden: boolean,
}

-- Plain shapes of one color that came one after another: the first and the last of them, the box around them and the highest level among them.
type PieceRun = {
	from: number,
	to: number,
	color: number,
	alpha: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
	high: number,
}

type Mode = "screen" | "draw" | "skip" | "background" | "mask"

-- The sprites of one look: the first `used` show this frame, and `last` did in the frame before.
type Pool = {
	look: Backend.Look,
	slots: { Slot },
	used: number,
	last: number,
	idle: number,
	-- Its key, if it is of an image made as the game runs.
	object: string?,
	-- How many more there are that pictures have.
	out: number,
	-- Of an image that is one of an animation's, all of them that were shown, by their numbers, and its own.
	turns: { [number]: Pool }?,
	turn: number,
	-- Whether it is among those of its font's page whose text another may take (linePool).
	waits: boolean?,
	-- Of a sheet: the first slot of each size (sizesOf), and whether this frame has written them down.
	sizes: { [number]: Slot }?,
	sorted: boolean,
	-- The first slot in each cell of the world, once one was looked for by its place (nearest): of those that show, and maybe of some that don't.
	places: { [number]: Slot }?,
	-- In how many frames since then none was.
	unasked: number,
}

-- A text of a font's page (written): how wide the host sets it, for the font at size 1, where in it the middle of each letter is, and its pool. Then
-- whether each letter is where the game has it when the text is so wide and high.
type Line = { em: number, middles: { number }, pool: Pool?, width: number, height: number, fits: boolean }

-- What a picture has at one place in its order: as show was asked for it, with x and y from the picture's place.
type Item = {
	pool: Pool,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number,
}

-- A picture that is shown (src/view/Pictures.luau): the sprites of one thing on one layer, which go where it goes together. If the
-- backend has groups, they are one there, which moves as one sprite. Otherwise it has sprites of its own, which come from the pools
-- and go back there.
type Shot = {
	picture: any,
	-- What of the picture they show (Pictures.Picture).
	version: number,
	tone: number,
	-- The frame that had it last.
	seen: number,
	owner: number,
	-- The first `count` of these are in it.
	items: { Item },
	count: number,
	-- What moves: a sprite for each, or one for the group, with the pool that each is from, which a group's isn't.
	slots: { Slot },
	pools: { Pool },
	group: Backend.Sprite?,
	-- Of each of those, where it is from the picture's place, its turn and its level in the picture, from 0, four numbers, as the
	-- picture was drawn.
	places: { number },
	-- How many levels they take.
	tall: number,
	-- Where the backend was last told they are: the picture's place, its turn and its lowest level, which is 0 before that.
	x: number,
	y: number,
	turn: number,
	level: number,
}

-- The picture that is on the screen while the next one is worked out, whose slots say already where that has them.
type Old = {
	-- Which of the entities each of its own is in the new list, or 0, where each is shown, how far one may be off, and whether it goes on now and did
	-- since the new one was begun.
	to: { number },
	x: { number },
	y: { number },
	still: { number },
	goes: { boolean },
	went: { boolean },
	-- What they own: the sprites, whose each is, and where it was as the new one was begun.
	count: number,
	slots: { any },
	owners: { number },
	places: { number },
	-- From which of those on they are the shadows of a crowd (Herd.glide): how far each is from its unit, and whether it went since.
	casts: number,
	offX: { number },
	offY: { number },
	castWent: { boolean },
	-- What glides, and to where: `moved` and `placements` are the new one's.
	moved: { Backend.Sprite },
	placements: { number },
	-- By sprite, those that were sent where they belong as the new one is laid down.
	sent: { [any]: boolean },
}

export type SpriteFrame = typeof(setmetatable(
	{} :: {
		backend: Backend.Backend,
		levels: Levels.Levels,
		-- The frame's own, and those within a picture, which levels is while one is filled.
		outerLevels: Levels.Levels,
		innerLevels: Levels.Levels,
		-- The pictures that are shown, by what the list has, and in the order they came. The one that is filled now.
		shots: { [any]: Shot },
		shotOrder: { Shot },
		into: Shot?,
		-- What went back to the pools and is to be hidden.
		leaving: { Backend.Sprite },
		pools: { [string]: Pool },
		-- The pools in the order they were made, so that nothing depends on a hash table's order.
		order: { Pool },
		moved: { Backend.Sprite },
		placements: { number },
		moves: number,
		-- How many sprites there are, without the kept lists' own.
		made: number,
		-- What owns the sprite that is shown next (DrawList.owners), and the sprites on the screen that have an owner: which,
		-- and whose. The owners, and where they are shown.
		owner: number,
		ownedCount: number,
		ownedSlots: { Slot },
		ownedBy: { number },
		-- Whether a sprite looks for one that has its size already (ofSize), and those that wait for what the others leave
		-- (settle): their pools, and WAIT numbers of each.
		sized: boolean,
		-- near: Options', but not while those that waited are shown.
		near: number?,
		waits: number,
		waitPools: { Pool },
		waitNumbers: { number },
		entityCount: number,
		-- One in how many units glides in a frame (glide), and which were on turn in the last.
		turns: number,
		turn: number,
		entities: { any },
		entityX: { number },
		entityY: { number },
		-- How far each goes in a glide.
		wentX: { number },
		wentY: { number },
		-- The units that are one sprite each, once there were any.
		herd: Herd.Herd?,
		-- What keeps all that is told while a picture is worked out in slices, and the one that is still shown then.
		later: LaidDown.LaidDown?,
		old: Old?,
		-- The tables of the last one that was, for the next.
		spareOld: Old?,
		-- How far outside the frame's box sprites are shown too.
		beside: number,
		triangles: { Shapes.RightTriangle },
		-- The width of the edge around what is drawn now, in the list's units, or 0, and the shapes that get it.
		edge: number,
		shields: Shields.Shields,
		-- How many commands were shown already, with one before them.
		past: number,
		onStep: ((list: any, index: number) -> ())?,
		-- How many frames a pool keeps sprites it doesn't use.
		keep: number,
		find: Find?,
		-- A number for each font's page seen, to name its pools by.
		pages: { [any]: number },
		-- The pools of each fluid's images (follow).
		fluids: { [string]: { [number]: Pool } },
		-- The pool of each nine patch's texture (sliced), and whether they are used in this frame.
		slicePools: { [any]: Pool },
		slices: boolean,
		-- Of each font's page, its texts, how many of them there are, and the pools of those that aren't shown, those that left first in front (written).
		-- Then whether texts are one sprite in this frame, and the letters of the one in hand: what they are, and where each begins and ends.
		texts: { [any]: { [string]: Line } },
		textCount: number,
		unread: { [any]: { Pool } },
		lines: boolean,
		codes: { number },
		starts: { number },
		ends: { number },
		pageCount: number,
		options: Options,
		boards: Boards?,
		-- What each texture showed.
		shown: { [any]: { [number]: Shown } },
		-- How many parts of a texture have a pool of their own, and what shows the others.
		parts: { [any]: number },
		sliding: { [any]: Shown },
		quick: { [any]: Quick },
		printed: { [any]: { [number]: Printed } },
		-- The pool of plain rectangles.
		rects: Pool?,
		-- Differences smaller than these aren't told: of a place or a size, in the list's units, and of a turn, in degrees
		-- times the sprite's width and height together.
		still: number,
		stillTurn: number,
		-- The transform now, as Mat.val holds it, or nil for none: the list's own, after the projection's.
		transform: { number }?,
		inner: { number }?,
		outer: { number }?,
		-- The projection now, as it was set.
		projection: { number }?,
		-- The lists that are kept, by their spot or their step, and in the order they came.
		kept: { [any]: Kept },
		keptOrder: { any },
		-- What a kept list's own frame has its sprites said to, in place of showing them.
		standing: Standing.Standing?,
		plates: Plates?,
		-- Those of lists that are let go of, which give their sprites back by and by, and how many more there may be in this frame of what
		-- isn't seen.
		going: { Standing.Standing },
		ahead: number,
		-- How many sprites that aren't there yet may come in a frame after the camera jumped: a host's to set, all at once without it. Then
		-- how many still may in this frame, whether the camera jumped, and whether some have to wait for the next one, which the host has
		-- to show soon. What is drawn first, the lowest, comes first.
		comes: number?,
		-- The same for every frame but the first of a world, whether the camera jumped or not, without what stands in chunks: hundreds that
		-- begin at once, as the effects of a whole schematic, come over some frames.
		bursts: number?,
		left: number,
		jumped: boolean,
		pending: boolean,
		-- Whether nothing was shown yet, or all of it was destroyed.
		first: boolean,
		-- The host's, for what nobody sees yet (Stage.prepare). paced: in each frame at most `comes` sprites come, those that are hidden and come back
		-- too, as if the camera had jumped just now. again: the list was shown before, and only what is pending comes. What it draws into
		-- images of their own, which others may have drawn into since, isn't drawn again.
		paced: boolean,
		again: boolean,
		-- The layer of the kept lists that came one after another last, and their level.
		runLayer: any,
		-- The first layer over the ground (Options), until a frame's list begins.
		ground: number?,
		runLevel: number,
		frame: number,
		-- The pools that can lend a sprite, and the frame in which they were looked for (lent).
		lenders: { Pool },
		lentAt: number,
		-- What becomes of draws now, and before each buffer that hasn't ended.
		mode: Mode,
		modes: { Mode },
		fade: number,
		-- The scissor now, in the list's units: left, bottom, right, top.
		scissored: boolean,
		-- Whether this frame's lights are worked out (light), and whether that made them new.
		lighted: boolean,
		lit: boolean,
		-- Whether a stencil is on, the box around what its mask has so far, and the scissor that was there before it, or none.
		masked: boolean,
		mask: { number },
		before: { number }?,
		-- Whether a mask shows no more than what is asked for of it, where that isn't all that the frame sees. The host sets it.
		parted: boolean,
		-- Where on the screen what is drawn goes (Gl.viewport), in the list's units: its left, bottom, width and height.
		viewport: { number },
		clip: { number },
		-- What it cuts off the sprite that is shown next, and false if that is sure to be nothing.
		cut: { number },
		cuts: boolean,
		-- What the sprite that is shown next has of an image that repeats, or of a sheet: u, v, u2 and v2.
		part: { number },
		-- What the frame sees: left, bottom, right, top.
		box: { number },
		-- The plain shapes that wait for their level (piece): how many, PIECE numbers of each, the box around them, and the runs of one color.
		pieces: number,
		pieceNumbers: { number },
		pieceBox: { number },
		pieceRuns: { PieceRun },
		runCount: number,
	},
	SpriteFrame
))

-- Differences smaller than these aren't sent: a hundredth of a pixel, at 32 pixels to a tile.
local STILL = 0.0025
local STILL_TURN = 0.01
-- How many numbers a shape that waits has (piece), how many wait at most, and how far apart, in units, two may be that belong together: a
-- dash and the next. The opposite sides of a box may be further apart (opposite).
local PIECE, PIECES, NEAR_PIECE = 13, 1024, 12
-- After how many runs of one color those that wait are shown before one of another color that touches none of them, which begins another
-- shape, and before any: each is compared with the runs before it. Drawf.dashRect has eight.
local FEW_RUNS, MOST_RUNS = 8, 32
-- Shapes that cover each other by less than this, in units, only touch.
local TOUCH = 1e-3
-- How many images a fluid has (Liquid.animationFrames), and how many of them a frame may be ahead of the last one.
local FLUID_FRAMES, BACK = 50, 10
-- By how many units what is drawn of a mask may be less than what is seen, and still all of it.
local CUTS = 1
-- How many parts of a texture have pools, sprites and white images of their own. A region that is cut elsewhere in each frame, as the top of
-- a payload conveyor, would have new ones in each. From here on all parts share a pool, and each sprite is told its own (Look.cuts).
local PARTS = 16
local NONE: { [number]: Herd.Slot } = table.freeze({}) :: any
-- A group shows what is in it.
local GROUP: Backend.Look = table.freeze({ kind = "image", u = 0, v = 0, u2 = 1, v2 = 1 }) :: any
-- A sprite's bytes in the draw list's data, which DrawList.luau lays out. Reading them here is several calls less for each.
local STRIDE = 92
-- How far an image on the ground is over the next, in levels.
local FINE = Levels.FINE
local readu8, readu32, readf32 = buffer.readu8, buffer.readu32, buffer.readf32
-- How wide what covers the line between two triangles is, in the screen's pixels.
local JOIN = 2
-- How far apart two corners of a disc's quads may be that are the same one, in the list's units.
local AROUND = 0.01
-- How far apart, of 255, the ends of a rectangle's color are that is shown to run from one to the other, and not as their average. A line's
-- color often changes a little from piece to piece.
local RUNS = 24
-- A ring has at least this many sides, and at this alpha it is solid.
local LEAST_SIDES, SOLID = 8, 0.99
-- The segments of a ring that isn't solid may cover each other at the corners by this much of the line's width (Shapes.strip): with nine sides or
-- more. With fewer, each has its ends cut as they are, which takes three sprites for one.
local COVERS = 0.4
-- A mix color this faint, of 255, is only a tint: it isn't worth a sprite.
local FAINT = 26
-- Nor is one that no pixel of the sprite is further from, however strong: a mech's leg, that is drawn in two grays, turns toward
-- the lighter of them with each step. By the color alone, so that it isn't there in one frame and gone in the next.
local NEAR = 28
-- A quad that isn't turned is a rectangle if its sides are longer than this, as Shapes.box has it.
local UPRIGHT = 1e-4
-- And one from here on is the whole color: a packed color's alpha is even (Color.toFloatBits).
local MIXED = 254
-- What upstream's shaders for things being made do. unitbuild.frag leaves a band as wide as where a sine is over 0.9 free
-- of its color. blockbuild.frag's border is 3.5 of the sprite's pixels wide, and of 20 pixels along it 15 have it.
local OUTSIDE_BAND = 1 - 2 * math.acos(0.9) / math.pi
local BORDER, DASHED = 3.5 / 4, 0.75

function SpriteFrame.new(backend: Backend.Backend, options: Options?): SpriteFrame
	local given: Options = options or {}
	local levels = Levels.new(given.cell, given.shift, given.ahead ~= nil)
	local self: SpriteFrame = setmetatable({
		boards = nil :: Boards?,
		backend = backend,
		levels = levels,
		outerLevels = levels,
		innerLevels = Levels.new(given.cell, given.shift),
		shots = {},
		shotOrder = {},
		into = nil :: Shot?,
		leaving = {},
		pools = {},
		order = {},
		moved = {},
		placements = {},
		moves = 0,
		made = 0,
		owner = 0,
		ownedCount = 0,
		ownedSlots = {},
		ownedBy = {},
		entityCount = 0,
		turns = 1,
		turn = 0,
		entities = {},
		entityX = {},
		entityY = {},
		wentX = {},
		wentY = {},
		herd = nil :: Herd.Herd?,
		later = nil :: LaidDown.LaidDown?,
		old = nil :: Old?,
		spareOld = nil :: Old?,
		beside = 0,
		triangles = {},
		edge = 0,
		shields = Shields.new(),
		past = 0,
		onStep = nil :: ((list: any, index: number) -> ())?,
		keep = 600,
		find = given.find,
		pages = {},
		fluids = {},
		slicePools = {},
		slices = false,
		texts = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: { [string]: Line } },
		textCount = 0,
		unread = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: { Pool } },
		lines = false,
		codes = {},
		starts = {},
		ends = {},
		pageCount = 0,
		options = given,
		shown = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: { [number]: Shown } },
		parts = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: number },
		sliding = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: Shown },
		quick = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: Quick },
		printed = (setmetatable({}, { __mode = "k" }) :: any) :: { [any]: { [number]: Printed } },
		rects = nil :: Pool?,
		sized = false,
		near = given.near,
		waits = 0,
		waitPools = {},
		waitNumbers = {},
		still = STILL,
		stillTurn = 0,
		transform = nil :: { number }?,
		inner = nil :: { number }?,
		outer = nil :: { number }?,
		projection = nil :: { number }?,
		kept = {},
		keptOrder = {},
		standing = nil :: Standing.Standing?,
		plates = given.plates,
		going = {},
		ahead = 0,
		comes = nil :: number?,
		bursts = nil :: number?,
		left = math.huge,
		jumped = false,
		pending = false,
		paced = false,
		again = false,
		first = true,
		runLayer = nil :: any,
		ground = nil :: number?,
		runLevel = 0,
		frame = 0,
		lenders = {},
		lentAt = -1,
		mode = "screen" :: Mode,
		modes = {},
		fade = 1,
		scissored = false,
		lighted = false,
		lit = false,
		masked = false,
		mask = { 0, 0, 0, 0 },
		before = nil :: { number }?,
		parted = false,
		viewport = { 0, 0, 0, 0 },
		clip = { 0, 0, 0, 0 },
		cut = { 0, 0, 0, 0 },
		cuts = false,
		part = { 0, 0, 1, 1 },
		box = { 0, 0, 0, 0 },
		pieces = 0,
		pieceNumbers = {},
		pieceBox = { 0, 0, 0, 0 },
		pieceRuns = {},
		runCount = 0,
	}, SpriteFrame)
	if given.boards ~= nil then
		self.boards = given.boards(function(...: any): ...any
			return (self :: any):resolve(...)
		end)
	end
	return self
end

local function poolOf(
	self: SpriteFrame,
	key: string,
	kind: "image" | "rect" | "triangle" | "glyph",
	image: string?,
	u: number,
	v: number,
	u2: number,
	v2: number
): Pool
	local pool = self.pools[key]
	if pool == nil then
		pool = {
			look = { kind = kind, image = image, u = u, v = v, u2 = u2, v2 = v2 },
			slots = {},
			used = 0,
			last = 0,
			idle = 0,
			object = nil,
			out = 0,
			turns = nil,
			turn = 0,
			sizes = nil,
			sorted = false,
			places = nil,
			unasked = 0,
		}
		self.pools[key] = pool
		table.insert(self.order, pool)
	end
	return pool
end

-- A texture's name: the error sprite's for a region without a texture, or a texture without a name.
local function nameOf(texture: any): string
	return if texture == nil or texture.name == nil then "error" else texture.name
end

local function rectPool(self: SpriteFrame): Pool
	local pool = self.rects or poolOf(self, "\0rect", "rect", nil, 0, 0, 1, 1)
	self.rects = pool
	return pool
end

-- The pool of an image between texture coordinates. The one white pixel is a plain rectangle.
local function imagePool(self: SpriteFrame, image: string, u: number, v: number, u2: number, v2: number): Pool
	if image == "white" then
		return rectPool(self)
	end
	local part = if u == 0 and v == 0 and u2 == 1 and v2 == 1 then "" else `\0{u}\0{v}\0{u2}\0{v2}`
	local pool = poolOf(self, image .. part, "image", image, u, v, u2, v2)
	if pool.turns == nil and self.backend.setLook ~= nil then
		local fluid, turn = string.match(image, "^(fluid%-%a+%-)(%d+)$")
		if fluid ~= nil and turn ~= nil then
			local turns = self.fluids[fluid .. part] or {}
			self.fluids[fluid .. part] = turns
			pool.turns, pool.turn = turns, tonumber(turn) :: number
			turns[pool.turn] = pool
		end
	end
	return pool
end

-- A fluid's next image takes the place of the one before wherever that was shown: all of a base's tanks and conduits change theirs in one frame. So the
-- pool gets the sprites of the one before, which only have to show another image, where as many others would be made or moved, and those hidden.
local function follow(pool: Pool, turns: { [number]: Pool })
	for back = 1, BACK do
		local before = turns[(pool.turn - back) % FLUID_FRAMES]
		if before ~= nil and before ~= pool and before.last > 0 and before.used == 0 then
			pool.slots, before.slots = before.slots, pool.slots
			pool.last, before.last = before.last, pool.last
			return
		end
	end
end

-- The pool of a character of a font.
local function glyphPool(self: SpriteFrame, page: any, code: number): Pool
	local number = self.pages[page]
	if number == nil then
		number = self.pageCount + 1
		self.pageCount = number
		self.pages[page] = number
	end
	local key = `\0glyph{number}\0{code}`
	local pool = self.pools[key]
	if pool == nil then
		pool = poolOf(self, key, "glyph", nil, 0, 0, 1, 1)
		pool.look.code, pool.look.font = code, page.font
	end
	return pool
end

-- The pool of a sheet (src/view/Bursts), an image made as the game runs that stays: all of its cells, each of which has its part of it.
local function cellPool(self: SpriteFrame, object: any): Pool
	local number = self.pages[object]
	if number == nil then
		number = self.pageCount + 1
		self.pageCount = number
		self.pages[object] = number
	end
	local pool = poolOf(self, `\0cells{number}`, "image", nil, 0, 0, 1, 1)
	pool.look.object, pool.look.cells = object, true
	return pool
end

-- The pool of a part of an image made as the game runs that stays, and that has no other parts to speak of (src/view/Paints).
local function partPool(self: SpriteFrame, object: any, u: number, v: number, u2: number, v2: number): Pool
	local number = self.pages[object]
	if number == nil then
		number = self.pageCount + 1
		self.pageCount = number
		self.pages[object] = number
	end
	local pool = poolOf(self, `\0part{number}\0{u}\0{v}\0{u2}\0{v2}`, "image", nil, u, v, u2, v2)
	pool.look.object = object
	return pool
end

-- The pool of all further parts of an image that is cut in many ways.
local function slidingPool(self: SpriteFrame, image: string): Pool
	local pool = poolOf(self, image .. "\0sliding", "image", image, 0, 0, 1, 1)
	pool.look.cuts = true
	return pool
end

local SPACE = 32

-- What a texture shows between texture coordinates, the first time it is asked for.
local function newShown(self: SpriteFrame, given: any, u: number, v: number, u2: number, v2: number): Shown
	local texture = given
	local shown: Shown = { u = u, v = v, u2 = u2, v2 = v2, grown = false, moveX = 0, moveY = 0, growX = 1, growY = 1 }
	if texture ~= nil and texture.object ~= nil then
		shown.pool = if texture.single
			then partPool(self, texture.object, u, v, u2, v2)
			else cellPool(self, texture.object)
		return shown
	end
	if self.find ~= nil then
		local code, region = self.find(texture, u, v, u2, v2)
		if code ~= nil then
			shown.pool = if code == SPACE then nil else glyphPool(self, texture, code)
			return shown
		elseif region ~= nil then
			texture = region.texture
			u, v = math.min(region.u, region.u2), math.min(region.v, region.v2)
			u2, v2 = math.max(region.u, region.u2), math.max(region.v, region.v2)
		end
	end
	local cropped = self.options.cropped
	if cropped ~= nil and texture ~= nil then
		local left, top, right, bottom = cropped(texture)
		if left == u and top == v and right == u2 and bottom == v2 then
			shown.grown = true
			shown.growX, shown.growY = 1 / (u2 - u), 1 / (v2 - v)
			-- Texture coordinates go down, and the world's up.
			shown.moveX = (0.5 - (u + u2) / 2) * shown.growX
			shown.moveY = ((v + v2) / 2 - 0.5) * shown.growY
			shown.image, shown.at = nameOf(texture), { u, v, u2, v2 }
			u, v, u2, v2 = 0, 0, 1, 1
		end
	end
	local pool = imagePool(self, nameOf(texture), u, v, u2, v2)
	shown.pool = pool
	-- Only the world's backend can: nothing on the screen is cut so.
	if
		texture == given
		and texture ~= nil
		and self.backend.setLook ~= nil
		and pool.look.kind == "image"
		and (u ~= 0 or v ~= 0 or u2 ~= 1 or v2 ~= 1)
	then
		local parts = (self.parts[texture] or 0) + 1
		self.parts[texture] = parts
		if parts >= PARTS then
			local sliding = table.clone(shown)
			sliding.pool, sliding.sliding = slidingPool(self, nameOf(texture)), true
			sliding.image, sliding.at = nameOf(texture), { u, v, u2, v2 }
			self.sliding[texture] = sliding
		end
	end
	return shown
end

local NO_TEXTURE = table.freeze({})

-- What shows a texture in the look of what it is a part of.
local function dressed(self: SpriteFrame, look: any, texture: any): any
	local skinned = self.options.skinned
	if look == nil or look.skin == nil or skinned == nil or texture == nil then
		return texture
	end
	return skinned(texture, look.skin) or texture
end

local function shownOf(self: SpriteFrame, texture: any, u: number, v: number, u2: number, v2: number): Shown
	local minU, minV, maxU, maxV = math.min(u, u2), math.min(v, v2), math.max(u, u2), math.max(v, v2)
	local all = self.shown[texture or NO_TEXTURE]
	if all == nil then
		all = {}
		self.shown[texture or NO_TEXTURE] = all
	end
	local key = minU * 65536 + minV * 256 + maxU * 16 + maxV
	local first = all[key]
	local shown: Shown? = first
	while shown ~= nil do
		if shown.u == minU and shown.v == minV and shown.u2 == maxU and shown.v2 == maxV then
			return shown
		end
		shown = shown.next
	end
	local sliding = if texture ~= nil then self.sliding[texture] else nil
	if sliding ~= nil then
		local at, part = sliding.at :: { number }, self.part
		sliding.u, sliding.v, sliding.u2, sliding.v2 = minU, minV, maxU, maxV
		at[1], at[2], at[3], at[4] = minU, minV, maxU, maxV
		part[1], part[2], part[3], part[4] = minU, minV, maxU, maxV
		return sliding
	end
	local new = newShown(self, texture, minU, minV, maxU, maxV)
	new.next = first
	all[key] = new
	return new
end

-- The pool of an image made as the game runs: of a part of it, or of all of it, which repeats.
local function objectPool(
	self: SpriteFrame,
	object: any,
	u: number,
	v: number,
	u2: number,
	v2: number,
	repeats: boolean?,
	cuts: boolean?
): Pool
	local number = self.pages[object]
	if number == nil then
		number = self.pageCount + 1
		self.pageCount = number
		self.pages[object] = number
	end
	local key = if repeats
		then `\0object{number}\0repeats`
		elseif cuts then `\0object{number}\0sliding`
		else `\0object{number}\0{u}\0{v}\0{u2}\0{v2}`
	local pool = self.pools[key]
	if pool == nil then
		pool = poolOf(self, key, "image", nil, u, v, u2, v2)
		pool.look.object, pool.look.repeats, pool.look.cuts, pool.object = object, repeats, cuts, key
	end
	return pool
end

-- Cuts a turned rectangle, such as a line, to a scissor by its length: what of its middle line is inside stays. Its ends
-- stay square, so a corner can stand out by half its thickness.
local function shortened(
	clip: { number },
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number
): (boolean, number, number, number, number)
	local quarter = math.round(rotation / 90)
	if math.abs(rotation - quarter * 90) < 1e-3 then
		-- Its sides are the box's.
		local over = quarter % 2 == 1
		local halfX, halfY = (if over then height else width) / 2, (if over then width else height) / 2
		local left, bottom = math.max(x - halfX, clip[1]), math.max(y - halfY, clip[2])
		local right, top = math.min(x + halfX, clip[3]), math.min(y + halfY, clip[4])
		if right <= left or top <= bottom then
			return false, x, y, width, height
		end
		local wide, high = right - left, top - bottom
		return true, (left + right) / 2, (bottom + top) / 2, if over then high else wide, if over then wide else high
	end
	local long = width >= height
	local angle = math.rad(if long then rotation else rotation + 90)
	local dx, dy = math.cos(angle), math.sin(angle)
	local half = (if long then width else height) / 2
	local from, to = -half, half
	for axis = 1, 2 do
		local at, along = if axis == 1 then x else y, if axis == 1 then dx else dy
		local low, high = clip[axis] - at, clip[axis + 2] - at
		if math.abs(along) < 1e-9 then
			if low > 0 or high < 0 then
				return false, x, y, width, height
			end
		else
			local a, b = low / along, high / along
			from, to = math.max(from, math.min(a, b)), math.min(to, math.max(a, b))
		end
	end
	if to <= from then
		return false, x, y, width, height
	elseif from == -half and to == half then
		return true, x, y, width, height
	end
	local middle, length = (from + to) / 2, to - from
	return true, x + dx * middle, y + dy * middle, if long then length else width, if long then height else length
end

-- Cuts a sprite to the scissor, before its level is asked for. False if nothing is left of it. Otherwise its box, smaller
-- for a plain rectangle, whose image has no part to lose.
local function clipped(
	self: SpriteFrame,
	kind: string,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number
): (boolean, number, number, number, number)
	local cut = self.cut
	cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
	if not self.scissored then
		return true, x, y, width, height
	end
	local clip = self.clip
	if kind == "rect" and rotation % 360 ~= 0 then
		return shortened(clip, x, y, width, height, rotation)
	end
	if rotation % 360 ~= 0 or kind == "triangle" or (kind ~= "rect" and self.backend.setCut == nil) then
		return x >= clip[1] and x <= clip[3] and y >= clip[2] and y <= clip[4], x, y, width, height
	end
	local left, bottom, right, top = x - width / 2, y - height / 2, x + width / 2, y + height / 2
	local insideLeft, insideBottom = math.max(left, clip[1]), math.max(bottom, clip[2])
	local insideRight, insideTop = math.min(right, clip[3]), math.min(top, clip[4])
	if insideRight <= insideLeft or insideTop <= insideBottom then
		return false, x, y, width, height
	end
	if kind == "rect" then
		return true,
			(insideLeft + insideRight) / 2,
			(insideBottom + insideTop) / 2,
			insideRight - insideLeft,
			insideTop - insideBottom
	end
	self.cuts = true
	cut[1], cut[2] = (insideLeft - left) / width, (insideBottom - bottom) / height
	cut[3], cut[4] = (right - insideRight) / width, (top - insideTop) / height
	return true, x, y, width, height
end

local function slotOf(sprite: Backend.Sprite, look: Backend.Look): Slot
	return {
		sprite = sprite,
		look = look,
		shown = false,
		x = 0,
		y = 0,
		level = 0,
		rotation = 0,
		width = -1,
		height = -1,
		flipX = false,
		flipY = false,
		color = -1,
		alpha = -1,
		cutLeft = 0,
		cutBottom = 0,
		cutRight = 0,
		cutTop = 0,
		isCut = false,
	}
end

local function colorSlot(self: SpriteFrame, slot: Slot, color: number, alpha: number)
	slot.color, slot.alpha = color, alpha
	self.backend:setColor(
		slot.sprite,
		bit32.extract(color, 0, 8) / 255,
		bit32.extract(color, 8, 8) / 255,
		bit32.extract(color, 16, 8) / 255,
		alpha
	)
end

-- How wide the cells are in which a sprite looks for the one that was nearest (nearest), and how many there may be from the bottom to the top. A cell
-- is a tile, so that what goes along a belt is in the middle of them and seldom has to look in others too: a tile's middle is a multiple of 8.
local NEAR_CELL, NEAR_SHIFT, NEAR_ACROSS = 8, 4, 65536

-- Takes a slot out of its pool's places.
local function unfile(slot: Slot)
	local key, places = slot.square, slot.places
	if key == nil or places == nil then
		return
	end
	local other: Slot? = places[key]
	if other == slot then
		places[key] = slot.beside :: any
	else
		while other ~= nil do
			local following = other.beside
			if following == slot then
				other.beside = slot.beside
				break
			end
			other = following
		end
	end
	slot.square, slot.places, slot.beside = nil, nil, nil
end

-- How many that show nothing a pool keeps for itself, and how many more it has for others to take one (lent).
local OWN, OVER = 8, 8

-- Whether what a pool has can be another's: an image that is told no part of it.
local function lends(pool: Pool): boolean
	local look = pool.look
	return look.kind == "image"
		and pool.turns == nil
		and not (look.cells or look.repeats or look.cuts or look.runs)
		and look.scene == nil
end

-- One that lies hidden in another image's pool, where there are more than that will need soon: to show another image costs less than to make a part.
-- Those of the backend that wait go first, as nobody will want them back.
-- When the items on belts become rows (src/view/Rows), hundreds of one look's go as hundreds of others come, and later the other way round.
local function lent(self: SpriteFrame, pool: Pool): Slot?
	local backend = self.backend
	if backend.setLook == nil or not lends(pool) or backend.waits ~= nil and (backend.waits :: any)(backend) then
		return nil
	end
	local lenders = self.lenders
	if self.lentAt ~= self.frame then
		self.lentAt = self.frame
		table.clear(lenders)
		for _, other in self.order do
			if #other.slots - math.max(other.used, other.last) >= OWN + OVER and lends(other) then
				table.insert(lenders, other)
			end
		end
	end
	while #lenders > 0 do
		local lender = lenders[#lenders]
		local slots = lender.slots
		local slot = slots[#slots]
		if
			lender == pool
			or #slots - math.max(lender.used, lender.last) <= OWN
			or slot.shown
			or slot.isCut
			or not (backend.setLook :: any)(backend, slot.sprite, pool.look)
		then
			lenders[#lenders] = nil
			continue
		end
		slots[#slots] = nil
		unfile(slot)
		slot.look = pool.look
		return slot
	end
	return nil
end

local function newSlot(self: SpriteFrame, pool: Pool): Slot
	local other = lent(self, pool)
	if other ~= nil then
		return other
	end
	self.made += 1
	return slotOf(self.backend:create(pool.look), pool.look)
end

-- A slot of another image's (follow) shows the pool's, or is a new one if that can't be.
local function relook(self: SpriteFrame, pool: Pool, slot: Slot): Slot
	local backend, look = self.backend, pool.look
	if (backend.setLook :: any)(backend, slot.sprite, look) then
		slot.look = look
		return slot
	end
	self.made -= 1
	slot.shown = false
	(backend.spare or backend.destroy)(backend, slot.sprite)
	return newSlot(self, pool)
end

-- Files a slot under the cell of the world that it is in now. Most stay in theirs from one picture to the next.
local function fileAt(slot: Slot, places: { [number]: Slot })
	local key = (slot.x + NEAR_SHIFT) // NEAR_CELL * NEAR_ACROSS + (slot.y + NEAR_SHIFT) // NEAR_CELL
	if key ~= slot.square then
		unfile(slot)
		-- One that is nowhere is in no cell.
		if key == key then
			slot.square, slot.places, slot.beside = key, places, places[key]
			places[key] = slot
		end
	end
end

-- Gives a picture's sprite back to its pool.
local function giveBack(self: SpriteFrame, pool: Pool, slot: Slot)
	pool.out -= 1
	table.insert(pool.slots, slot)
	if slot.shown then
		slot.shown = false
		table.insert(self.leaving, slot.sprite)
	end
end

-- Whether one more may come in this frame, which counts it.
local function mayCome(self: SpriteFrame): boolean
	self.left -= 1
	return self.left >= 0
end

-- One that a pool can spare for a picture.
local function takeOut(self: SpriteFrame, pool: Pool): Slot
	local slots = pool.slots
	local last = #slots
	pool.out += 1
	if last > pool.used then
		local slot = slots[last]
		slots[last] = nil
		pool.last = math.min(pool.last, last - 1)
		unfile(slot)
		return if slot.look ~= pool.look then relook(self, pool, slot) else slot
	end
	self.left -= 1
	return newSlot(self, pool)
end

-- What takes at least one in so many parts of the view never waits for a later frame.
local LARGE = 16
-- At how many of its pool's next ones a sprite looks for one that has its size, or is nearest to it.
local LOOKS = 12
-- A size that is off by less than so many units, or by less than this share of the new one, is near enough: nobody sees it for a picture.
local TINY, NEARLY = 4, 0.25
-- Sizes that differ by less than one in so many of a unit are one to sizesOf.
local GRAIN = 32
-- How many of those that the last frame didn't show sizesOf writes down too: a pool can keep hundreds.
local WAITING = 48
-- How many numbers show writes down of one that waits.
local WAIT = 15
-- By how much one may be off that is the one that was there, without a look (nearest).
local SAME = 0.5
-- One less than this away, squared, is the one: half the way from an item of a full belt to the next.
local NEAR_SURE = 2.56
-- What a unit that one is larger or smaller counts, in units that it is away: more than any way there is on the screen.
local MUCH = 1e5
-- How many frames a pool's places are kept up without one that asks for them.
local ASKED = 30
-- How much more the difference in size counts than the way, squared, for what nearest finds of a look whose sprites have to have theirs (byIndex).
local SIZED = 256

-- Has slot n of a pool be the one at `used`, and the one that was there be at n.
local function swap(pool: Pool, used: number, n: number)
	local slots = pool.slots
	local other = slots[used]
	local slot = slots[n]
	slots[used], slots[n] = slot, other
	slot.at, other.at = used, n
	if n > pool.last and other.shown then
		-- It is still to be hidden, if nobody takes it.
		pool.last = n
	end
end

-- Whether a pool's sprites are looked for by their size, however far down it they are. A sheet's are all that many units are made of, and
-- change places as they like, and a shield or a laser that goes takes many plain ones with it. An image's are mostly an effect's,
-- which grow or shrink in each picture, and one that is nearly right does.
local function byIndex(look: Backend.Look): boolean
	return look.cells or look.kind ~= "image"
end

local function sizeKey(width: number, height: number): number
	return math.floor(width * GRAIN + 0.5) * 0x1000000 + math.floor(height * GRAIN + 0.5)
end

-- The slots from `used` on that the last frame showed, by their size.
local function sizesOf(pool: Pool, used: number): { [number]: Slot }
	local slots, sizes = pool.slots, pool.sizes or {}
	if not pool.sorted then
		pool.sizes, pool.sorted = sizes, true
		table.clear(sizes)
		-- From the last, so that the first comes first.
		for n = math.min(#slots, pool.last + WAITING), used, -1 do
			local slot = slots[n]
			local key = sizeKey(slot.width, slot.height)
			if key == key then
				slot.at, slot.same = n, sizes[key]
				sizes[key] = slot
			end
		end
	end
	return sizes
end

-- Has the slot at `used` be one that has a size already, if there is one. Roblox shows where a part is at once, and how large it is a
-- picture later when much changes: one that was another triangle in the last picture is seen as that one, in the new one's place.
local function ofSize(pool: Pool, used: number, width: number, height: number, still: number): boolean
	local slots = pool.slots
	if byIndex(pool.look) then
		local sizes, key = sizesOf(pool, used), sizeKey(width, height)
		local slot = sizes[key]
		while slot ~= nil do
			sizes[key] = slot.same :: any
			local at = slot.at :: number
			-- One that was taken is before `used`, and one that a picture took isn't there (takeOut).
			if at >= used and slots[at] == slot then
				swap(pool, used, at)
				return true
			end
			slot = slot.same :: any
		end
		return false
	end
	for n = used + 1, math.min(#slots, used + LOOKS) do
		local slot = slots[n]
		local dw = slot.width - width
		if dw <= still and dw >= -still then
			local dh = slot.height - height
			if dh <= still and dh >= -still then
				swap(pool, used, n)
				return true
			end
		end
	end
	return false
end

-- The first time: all that the last frame showed and nobody has yet, and from then on each that is shown.
local function placesOf(pool: Pool): { [number]: Slot }
	local places = {}
	pool.places = places
	for n = math.min(#pool.slots, pool.last), 1, -1 do
		local slot = pool.slots[n]
		slot.at = n
		if slot.shown then
			fileAt(slot, places)
		end
	end
	return places
end

local function forgetPlaces(pool: Pool)
	pool.places = nil
	for _, slot in pool.slots do
		slot.square, slot.places, slot.beside = nil, nil, nil
	end
end

-- Has the slot at `used` be the one that was nearest to a place in the last frame, of those that nobody has yet, if one was near and about as large.
local function nearest(
	pool: Pool,
	used: number,
	x: number,
	y: number,
	width: number,
	height: number,
	near: number
): boolean
	local places = pool.places or placesOf(pool)
	pool.unasked = 0
	local column, row = (x + NEAR_SHIFT) // NEAR_CELL, (y + NEAR_SHIFT) // NEAR_CELL
	local own = column * NEAR_ACROSS + row
	local key, across, up = own, 0, 0
	local best: Slot?, least = nil, near * near
	for n = 1, 4 do
		local before: Slot? = nil
		local slot: Slot? = places[key]
		while slot ~= nil do
			local following = slot.beside
			if not slot.shown then
				-- It went, or a picture has it.
				if before == nil then
					places[key] = following :: any
				else
					before.beside = following
				end
				slot.square, slot.places, slot.beside = nil, nil, nil
				slot = following
				continue
			end
			if (slot.at :: number) >= used then
				local dx, dy = slot.x - x, slot.y - y
				local far = dx * dx + dy * dy
				if far < least then
					local dw, dh = slot.width - width, slot.height - height
					if dw ~= 0 or dh ~= 0 then
						far = if math.abs(dw) > math.max(TINY, math.abs(width) * NEARLY)
								or math.abs(dh) > math.max(TINY, math.abs(height) * NEARLY)
							then math.huge
							else far + (dw * dw + dh * dh) * if byIndex(pool.look) then SIZED else 1
					end
					if far < least then
						best, least = slot, far
						if far < NEAR_SURE then
							break
						end
					end
				end
			end
			before = slot
			slot = following
		end
		if least < NEAR_SURE then
			break
		elseif n == 1 then
			-- Then the cells on the sides that it is nearer to, where a nearer one may be.
			local overX = x + NEAR_SHIFT - column * NEAR_CELL
			local overY = y + NEAR_SHIFT - row * NEAR_CELL
			across, up = -NEAR_ACROSS, -1
			if overX > NEAR_CELL / 2 then
				overX, across = NEAR_CELL - overX, NEAR_ACROSS
			end
			if overY > NEAR_CELL / 2 then
				overY, up = NEAR_CELL - overY, 1
			end
			if least <= overX * overX and least <= overY * overY then
				break
			end
			key = own + across
		elseif n == 2 then
			key = own + up
		else
			key = own + across + up
		end
	end
	if best == nil then
		return false
	end
	local at = (best :: Slot).at :: number
	if at ~= used then
		swap(pool, used, at)
	end
	return true
end

-- Has a sprite wait until all others of the frame have theirs (settle).
local function putOff(
	self: SpriteFrame,
	pool: Pool,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number
)
	local waits, numbers = self.waits, self.waitNumbers
	local at = waits * WAIT
	self.waits, self.waitPools[waits + 1] = waits + 1, pool
	numbers[at + 1], numbers[at + 2], numbers[at + 3], numbers[at + 4] = x, y, level, rotation
	numbers[at + 5], numbers[at + 6], numbers[at + 7], numbers[at + 8] = width, height, color, alpha
	numbers[at + 9], numbers[at + 10] = if flipX then 1 else 0, if flipY then 1 else 0
	numbers[at + 11] = self.owner
	table.move(self.part, 1, 4, at + 12, numbers)
end

-- Puts a sprite of a look on the screen, reusing the one that was as far down the pool in the last frame.
local function show(
	self: SpriteFrame,
	pool: Pool,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number
)
	local backend = self.backend
	local into = self.into
	if into ~= nil then
		local look, part = pool.look, self.part
		if look.cuts then
			-- It hears no part there.
			pool = if look.object ~= nil
				then objectPool(self, look.object, part[1], part[2], part[3], part[4])
				else imagePool(self, look.image :: string, part[1], part[2], part[3], part[4])
		end
		-- What becomes of it is fillShot's to say.
		local n = into.count + 1
		into.count = n
		local item = into.items[n]
		if item == nil then
			item = {} :: any
			into.items[n] = item
		end
		item.pool, item.x, item.y, item.level = pool, x - into.picture.x, y - into.picture.y, level - 1
		item.rotation, item.width, item.height = rotation, width, height
		item.flipX, item.flipY, item.color, item.alpha = flipX, flipY, color, alpha
		return
	end
	local standing = self.standing
	if standing ~= nil then
		local look = pool.look
		standing:say(
			look,
			x,
			y,
			level,
			rotation,
			width,
			height,
			flipX,
			flipY,
			color,
			alpha,
			if look.repeats or look.cells or look.cuts or look.runs then self.part else nil
		)
		return
	end
	local used = pool.used + 1
	pool.used = used
	if used == 1 and pool.last == 0 and pool.turns ~= nil then
		follow(pool, pool.turns)
	end
	local slot = pool.slots[used]
	if slot == nil then
		local box = self.box
		if self.left <= 0 and math.abs(width * height) * LARGE < (box[3] - box[1]) * (box[4] - box[2]) then
			-- It comes in the next frame, or the one after. What lies over much of the view, as the ambient light does, can't: all would
			-- be bright, and then dark.
			pool.used, self.pending = used - 1, true
			return
		end
		self.left -= 1
		slot = newSlot(self, pool)
		pool.slots[used] = slot
	elseif self.paced and not slot.shown and not mayCome(self) then
		pool.used, self.pending = used - 1, true
		return
	elseif pool.turns ~= nil and slot.look ~= pool.look then
		slot = relook(self, pool, slot)
		pool.slots[used] = slot
	elseif self.near ~= nil and pool.turns == nil and not pool.look.cells and used <= pool.last then
		local dx, dy = slot.x - x, slot.y - y
		if
			dx > SAME
			or dx < -SAME
			or dy > SAME
			or dy < -SAME
			or not slot.shown
			or math.abs(slot.width - width) > self.still
			or math.abs(slot.height - height) > self.still
		then
			if nearest(pool, used, x, y, width, height, self.near) then
				slot = pool.slots[used]
			elseif not self.cuts then
				-- One that comes later may be the one that was there.
				pool.used = used - 1
				putOff(self, pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
				return
			end
		end
	elseif self.sized and pool.turns == nil then
		local dw, dh = math.abs(slot.width - width), math.abs(slot.height - height)
		local far = dw > TINY and dw > math.abs(width) * NEARLY or dh > TINY and dh > math.abs(height) * NEARLY
		if far or (dw > self.still or dh > self.still) and byIndex(pool.look) then
			if ofSize(pool, used, width, height, self.still) then
				slot = pool.slots[used]
			elseif far and not self.cuts then
				-- One that comes later may want that one.
				pool.used = used - 1
				putOff(self, pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
				return
			end
		end
	end
	local owner = self.owner
	if owner ~= 0 then
		local owned = self.ownedCount + 1
		self.ownedCount = owned
		self.ownedSlots[owned], self.ownedBy[owned] = slot, owner
	end
	local still = self.still
	local dw, dh = slot.width - width, slot.height - height
	if dw > still or dw < -still or dh > still or dh < -still then
		slot.width, slot.height = width, height
		backend:setSize(slot.sprite, width, height)
	end
	if slot.flipX ~= flipX or slot.flipY ~= flipY then
		slot.flipX, slot.flipY = flipX, flipY
		backend:setFlip(slot.sprite, flipX, flipY)
	end
	if slot.color ~= color or slot.alpha ~= alpha then
		colorSlot(self, slot, color, alpha)
	end
	if self.cuts or slot.isCut then
		local setCut, cut = backend.setCut, self.cut
		if
			setCut ~= nil
			and (slot.cutLeft ~= cut[1] or slot.cutBottom ~= cut[2] or slot.cutRight ~= cut[3] or slot.cutTop ~= cut[4])
		then
			slot.cutLeft, slot.cutBottom, slot.cutRight, slot.cutTop = cut[1], cut[2], cut[3], cut[4]
			slot.isCut = cut[1] ~= 0 or cut[2] ~= 0 or cut[3] ~= 0 or cut[4] ~= 0
			setCut(backend, slot.sprite, cut[1], cut[2], cut[3], cut[4])
		end
	end
	local look = pool.look
	if look.repeats or look.cells or look.cuts or look.runs then
		local part, told = self.part, slot.part
		if told == nil or told[1] ~= part[1] or told[2] ~= part[2] or told[3] ~= part[3] or told[4] ~= part[4] then
			slot.part, slot.cell = table.move(part, 1, 4, 1, told or {}), nil
			backend:setPart(slot.sprite, part[1], part[2], part[3], part[4])
		end
	end
	local dx, dy, turned = slot.x - x, slot.y - y, slot.rotation - rotation
	if
		dx > still
		or dx < -still
		or dy > still
		or dy < -still
		or slot.level ~= level
		or not slot.shown
		or (
			turned ~= 0
			and math.abs(turned) > STILL_TURN
			and math.abs(turned) * (math.abs(width) + math.abs(height)) > self.stillTurn
		)
	then
		slot.shown = true
		slot.x, slot.y, slot.level, slot.rotation = x, y, level, rotation
		if pool.places ~= nil then
			slot.at = used
			fileAt(slot, pool.places)
		end
		local moves = self.moves
		self.moved[moves + 1] = slot.sprite
		local at = moves * 4
		local placements = self.placements
		placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] = x, y, level, rotation
		self.moves = moves + 1
	end
end

-- Shows the plain shapes that waited, each where it was asked for, all over what is beneath any of them.
local function layPieces(self: SpriteFrame)
	local count, numbers, levels = self.pieces, self.pieceNumbers, self.levels
	self.pieces, self.runCount = 0, 0
	local base = levels.base
	for at = 0, (count - 1) * PIECE, PIECE do
		local under = levels:beneath(numbers[at + 1], numbers[at + 2], numbers[at + 3], numbers[at + 4]) :: number
		if under > base then
			base = under
		end
	end
	local box = self.pieceBox
	base = levels:stay((box[1] + box[3]) / 2, (box[2] + box[4]) / 2, (box[3] - box[1]) / 2, (box[4] - box[2]) / 2, base)
	-- What comes next may have its own already.
	local cut, cuts, owner = self.cut, self.cuts, self.owner
	local cutLeft, cutBottom, cutRight, cutTop = cut[1], cut[2], cut[3], cut[4]
	cut[1], cut[2], cut[3], cut[4], self.cuts = 0, 0, 0, 0, false
	local rects = rectPool(self)
	local wedges: Pool? = nil
	for at = 0, (count - 1) * PIECE, PIECE do
		local level = base + numbers[at + 5]
		levels:lay(numbers[at + 1], numbers[at + 2], numbers[at + 3], numbers[at + 4], level)
		local form = numbers[at + 13]
		local pool = rects
		if form ~= 0 then
			wedges = wedges or poolOf(self, "\0triangle", "triangle", nil, 0, 0, 1, 1)
			pool = wedges :: Pool
		end
		self.owner = numbers[at + 12]
		local run = self.pieceRuns[numbers[at + 11]]
		show(
			self,
			pool,
			numbers[at + 6],
			numbers[at + 7],
			level,
			numbers[at + 8],
			numbers[at + 9],
			numbers[at + 10],
			false,
			form == 2,
			run.color,
			run.alpha
		)
	end
	cut[1], cut[2], cut[3], cut[4], self.cuts, self.owner = cutLeft, cutBottom, cutRight, cutTop, cuts, owner
end

-- The levels, for what isn't a plain shape: those that wait are under it.
local function levelsFor(self: SpriteFrame): Levels.Levels
	if self.pieces > 0 then
		layPieces(self)
	end
	return self.levels
end

-- The level among those that wait of a shape in a box: over each of another color that it may cover. What is of its own color can be on its level.
local function overPieces(
	self: SpriteFrame,
	own: number,
	left: number,
	bottom: number,
	right: number,
	top: number
): number
	local numbers, runs, level = self.pieceNumbers, self.pieceRuns, 1
	local mine = runs[own]
	for r = own - 1, 1, -1 do
		local other = runs[r]
		if
			other.high < level
			or other.left >= right
			or other.right <= left
			or other.bottom >= top
			or other.top <= bottom
			or (other.color == mine.color and other.alpha == mine.alpha)
		then
			continue
		end
		-- A line is mostly drawn once wide and once thin, so the one it lies on is as far into its run as this one is.
		local like = other.from + mine.to - mine.from
		for i = if like <= other.to then other.from - 1 else other.from, other.to do
			local at = ((if i < other.from then like else i) - 1) * PIECE
			if
				numbers[at + 5] >= level
				and numbers[at + 1] - numbers[at + 3] < right - TOUCH
				and numbers[at + 1] + numbers[at + 3] > left + TOUCH
				and numbers[at + 2] - numbers[at + 4] < top - TOUCH
				and numbers[at + 2] + numbers[at + 4] > bottom + TOUCH
			then
				level = numbers[at + 5] + 1
				if level > other.high then
					break
				end
			end
		end
	end
	return level
end

-- Whether one is opposite the first that waits, as long as it and in line with it: a box's top, which Lines.rect draws right after its bottom.
local function opposite(self: SpriteFrame, x: number, y: number, halfX: number, halfY: number): boolean
	local first = self.pieceNumbers
	return (math.abs(x - first[1]) < TOUCH and math.abs(halfX - first[3]) < TOUCH)
		or (math.abs(y - first[2]) < TOUCH and math.abs(halfY - first[4]) < TOUCH)
end

-- Shows a plain shape: form 0 is a rectangle, 1 a triangle and 2 a mirrored one. boxX, boxY, halfX and halfY are the box around it, or around
-- all the parts of a shape that this is one of.
-- The camera is a perspective one, so what lies higher is drawn further out from the middle of the screen. With a level each, the sides of a box didn't meet
-- at its corners, and a circle went up like a winding staircase. So where the host says so (together), they wait for the ones that are drawn next, until
-- one isn't near them or something else is drawn. Then all go over what is beneath any of them.
local function piece(
	self: SpriteFrame,
	boxX: number,
	boxY: number,
	halfX: number,
	halfY: number,
	x: number,
	y: number,
	rotation: number,
	width: number,
	height: number,
	color: number,
	alpha: number,
	form: number
)
	local left, bottom, right, top = boxX - halfX, boxY - halfY, boxX + halfX, boxY + halfY
	local box, count = self.pieceBox, self.pieces
	if
		count > 0
		and (count >= PIECES or left > box[3] + NEAR_PIECE or right < box[1] - NEAR_PIECE or bottom > box[4] + NEAR_PIECE or top < box[2] - NEAR_PIECE)
		and (count >= PIECES or not opposite(self, boxX, boxY, halfX, halfY))
	then
		layPieces(self)
		count = 0
	elseif count > 0 and self.runCount >= FEW_RUNS then
		local run = self.pieceRuns[self.runCount]
		if
			(run.color ~= color or run.alpha ~= alpha)
			and (self.runCount >= MOST_RUNS or left > box[3] or right < box[1] or bottom > box[4] or top < box[2])
		then
			layPieces(self)
			count = 0
		end
	end
	if count == 0 then
		box[1], box[2], box[3], box[4] = left, bottom, right, top
	else
		box[1], box[2] = math.min(box[1], left), math.min(box[2], bottom)
		box[3], box[4] = math.max(box[3], right), math.max(box[4], top)
	end
	count += 1
	self.pieces = count
	local runs, own = self.pieceRuns, self.runCount
	local run = runs[own]
	if own == 0 or run.color ~= color or run.alpha ~= alpha then
		own += 1
		self.runCount = own
		run = runs[own]
		if run == nil then
			run = {} :: any
			runs[own] = run
		end
		run.from, run.color, run.alpha, run.high = count, color, alpha, 0
		run.left, run.bottom, run.right, run.top = left, bottom, right, top
	else
		run.left, run.bottom = math.min(run.left, left), math.min(run.bottom, bottom)
		run.right, run.top = math.max(run.right, right), math.max(run.top, top)
	end
	run.to = count
	local level = if own == 1 then 1 else overPieces(self, own, left, bottom, right, top)
	run.high = math.max(run.high, level)
	local numbers, at = self.pieceNumbers, (count - 1) * PIECE
	numbers[at + 1], numbers[at + 2], numbers[at + 3], numbers[at + 4] = boxX, boxY, halfX, halfY
	numbers[at + 5], numbers[at + 6], numbers[at + 7], numbers[at + 8] = level, x, y, rotation
	numbers[at + 9], numbers[at + 10], numbers[at + 11], numbers[at + 12] = width, height, own, self.owner
	numbers[at + 13] = form
end

-- Whether a shape in a box waits (piece). One that is over everything, and any other backend's, has a level at once.
local function mayWait(self: SpriteFrame, halfX: number, halfY: number): boolean
	if not self.options.together then
		return false
	end
	local cell = self.levels.cell
	return (halfX * 2 / cell + 2) * (halfY * 2 / cell + 2) <= Levels.MOST
end

-- Shows a plain rectangle.
local function plainRect(
	self: SpriteFrame,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	color: number,
	alpha: number
)
	local halfX, halfY = width / 2, height / 2
	if rotation ~= 0 then
		local angle = math.rad(rotation)
		local cos, sin = math.abs(math.cos(angle)), math.abs(math.sin(angle))
		halfX, halfY = cos * halfX + sin * halfY, sin * halfX + cos * halfY
	end
	rotation %= 360
	if mayWait(self, halfX, halfY) then
		piece(self, x, y, halfX, halfY, x, y, rotation, width, height, color, alpha, 0)
		return
	end
	local level = levelsFor(self):put(x, y, halfX, halfY)
	show(self, rectPool(self), x, y, level, rotation, width, height, false, false, color, alpha)
end

-- Shows those that wait, each with the one that is nearest its size of those that the others left, and with near the nearest of a few that are.
local function settle(self: SpriteFrame)
	local numbers, cut = self.waitNumbers, self.cut
	local sized, near = self.sized, self.near
	self.sized, self.near, self.cuts = false, nil, false
	cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
	local wait = if self.later ~= nil then self.later.wait else nil
	for n = 1, self.waits do
		if wait ~= nil and n % WAITS == 0 then
			wait()
		end
		local pool, at = self.waitPools[n], (n - 1) * WAIT
		local slots, used = pool.slots, pool.used + 1
		local width, height = numbers[at + 5], numbers[at + 6]
		if near == nil or not byIndex(pool.look) or not ofSize(pool, used, width, height, self.still) then
			local best, least = used, math.huge
			for i = used, math.min(#slots, used + LOOKS) do
				local slot = slots[i]
				local off = math.abs(slot.width - width) + math.abs(slot.height - height)
				if near ~= nil then
					-- Of those as large, the nearest that shows: then nobody has to go and another come.
					off = off * MUCH
						+ if slot.shown
							then math.abs(slot.x - numbers[at + 1]) + math.abs(slot.y - numbers[at + 2])
							else MUCH
				end
				if off < least then
					best, least = i, off
				end
			end
			if best ~= used then
				swap(pool, used, best)
			end
		end
		self.owner = numbers[at + 11]
		table.move(numbers, at + 12, at + 15, 1, self.part)
		show(
			self,
			pool,
			numbers[at + 1],
			numbers[at + 2],
			numbers[at + 3],
			numbers[at + 4],
			width,
			height,
			numbers[at + 9] == 1,
			numbers[at + 10] == 1,
			numbers[at + 7],
			numbers[at + 8]
		)
	end
	table.clear(self.waitPools)
	self.waits, self.sized, self.near, self.owner = 0, sized, near, 0
end

-- Whether a texture repeats, and is asked for with anything but all of it.
local function repeated(texture: any, u: number, v: number, u2: number, v2: number): boolean
	local across, down = texture.uWrap, texture.vWrap
	if (across == nil or across.name == "clampToEdge") and (down == nil or down.name == "clampToEdge") then
		return false
	end
	return math.min(u, u2) ~= 0 or math.min(v, v2) ~= 0 or math.max(u, u2) ~= 1 or math.max(v, v2) ~= 1
end

-- Shows a sprite of a texture that repeats. object is its image, if that was made as the game runs.
local function tiled(
	self: SpriteFrame,
	texture: any,
	object: any?,
	u: number,
	v: number,
	u2: number,
	v2: number,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number
)
	local left, top = math.min(u, u2), math.min(v, v2)
	-- How much of the image goes to a unit.
	local across, down = math.abs(u2 - u) / width, math.abs(v2 - v) / height
	if flipX then
		left = -math.max(u, u2)
	end
	if flipY then
		top = -math.max(v, v2)
	end
	-- A scissor makes it smaller, as it does a plain rectangle. Turned, it stays whole or goes, as an image does.
	local kind = if rotation % 360 == 0 then "rect" else "image"
	local shown, newX, newY, newWidth, newHeight = clipped(self, kind, x, y, width, height, rotation)
	if not shown then
		return
	end
	left += (newX - newWidth / 2 - x + width / 2) * across
	top += (y + height / 2 - newY - newHeight / 2) * down
	-- However far it has scrolled, it starts within the first image.
	left -= math.floor(left)
	top -= math.floor(top)
	local part = self.part
	part[1], part[2], part[3], part[4] = left, top, left + newWidth * across, top + newHeight * down

	local pool: Pool
	if object ~= nil then
		pool = objectPool(self, object, 0, 0, 1, 1, true)
	else
		local image = nameOf(texture)
		pool = poolOf(self, `{image}\0repeats`, "image", image, 0, 0, 1, 1)
		pool.look.repeats = true
	end
	local level = levelsFor(self):place(newX, newY, newWidth, newHeight, rotation)
	show(self, pool, newX, newY, level, rotation, newWidth, newHeight, false, false, color, alpha)
end

-- A color's red, green and blue as one number, tinted toward a mix color, and its alpha.
local function tint(list: any, color: number, mix: number): (number, number)
	local r, g, b, a = list.components(color)
	local mr, mg, mb, ma = list.components(mix)
	if ma > 0 then
		-- components stretches 254 to 255, so 255 is more than that: a channel would end below 0, and all of the color white.
		local t = math.min(1, ma / 255)
		r *= 1 + (mr / 255 - 1) * t
		g *= 1 + (mg / 255 - 1) * t
		b *= 1 + (mb / 255 - 1) * t
	end
	local packed = bit32.bor(math.round(r), bit32.lshift(math.round(g), 8), bit32.lshift(math.round(b), 16))
	return packed, math.min(1, a / 255)
end

-- What a sprite shows whose texture is a plain one, which is kept by its coordinates, or nil.
-- Whether all of a sprite is near a mix color as it is, in its own color. range: its darkest and lightest.
local function isNear(range: { number }, color: number, mix: number): boolean
	for n = 0, 2 do
		local own, to = bit32.extract(color, n * 8, 8) / 255, bit32.extract(mix, n * 8, 8)
		if to - range[n + 1] * own > NEAR or range[n + 4] * own - to > NEAR then
			return false
		end
	end
	return true
end

-- The white image that a sprite needs to be turned toward a mix color, or nil: it isn't there yet, or the color is faint. And
-- whether it needs none, since it is near that color as it is.
local function whiteOf(whites: Whites, texture: any, shown: Shown, color: number, mix: number): (any?, boolean)
	local range = shown.range
	if range ~= nil and isNear(range, color, mix) then
		return nil, true
	elseif bit32.rshift(mix, 24) <= FAINT then
		return nil, false
	end
	if shown.sliding then
		-- That of the whole image, which is cut as it is.
		return (whites:get(nameOf(texture), 0, 0, 1, 1)), false
	end
	local white, found = whites:get(nameOf(texture), shown.u, shown.v, shown.u2, shown.v2)
	if range == nil and found ~= nil then
		shown.range = found
		return white, isNear(found, color, mix)
	end
	return white, false
end

local function newQuick(self: SpriteFrame, texture: any, u: number, v: number, u2: number, v2: number): Quick?
	if texture.name == "framebuffer" or repeated(texture, u, v, u2, v2) then
		return nil
	end
	local shown = shownOf(self, texture, u, v, u2, v2)
	local pool = shown.pool
	if pool == nil or shown.sliding then
		return nil
	end
	local quick: Quick = {
		u = u,
		v = v,
		u2 = u2,
		v2 = v2,
		pool = pool,
		image = pool.look.kind == "image",
		cells = pool.look.cells == true,
		backX = u2 < u,
		backY = v2 < v,
		grown = shown.grown,
		moveX = shown.moveX,
		moveY = shown.moveY,
		growX = shown.growX,
		growY = shown.growY,
		shown = shown,
		next = self.quick[texture],
	}
	self.quick[texture] = quick
	return quick
end

local function finite(a: number, b: number, c: number, d: number, e: number): boolean
	return (a + b + c + d + e) * 0 == 0
end

-- Two affine transforms as Mat.val holds them: a after b. One that does nothing is nil.
local function after(a: { number }?, b: { number }?): { number }?
	if a == nil or b == nil then
		return a or b
	end
	return {
		a[1] * b[1] + a[4] * b[2],
		a[2] * b[1] + a[5] * b[2],
		0,
		a[1] * b[4] + a[4] * b[5],
		a[2] * b[4] + a[5] * b[5],
		0,
		a[1] * b[7] + a[4] * b[8] + a[7],
		a[2] * b[7] + a[5] * b[8] + a[8],
		1,
	}
end

-- What a projection does to what is drawn, on a screen that shows the box from (left, bottom), width by height: nothing
-- (nil) if it is the box's own, but for the rounding.
local function projected(m: { number }, left: number, bottom: number, width: number, height: number): { number }?
	local halfWidth, halfHeight = width / 2, height / 2
	local out = {
		m[1] * halfWidth,
		m[2] * halfHeight,
		0,
		m[4] * halfWidth,
		m[5] * halfHeight,
		0,
		(m[7] + 1) * halfWidth + left,
		(m[8] + 1) * halfHeight + bottom,
		1,
	}
	local function same(x: number, y: number): boolean
		return math.abs(out[1] * x + out[4] * y + out[7] - x) < STILL
			and math.abs(out[2] * x + out[5] * y + out[8] - y) < STILL
	end
	if same(left, bottom) and same(left + width, bottom) and same(left, bottom + height) then
		return nil
	end
	return out
end

local function sameTransform(a: { number }?, b: { number }?): boolean
	if a == nil or b == nil then
		return a == b
	end
	for i = 1, 8 do
		if math.abs(a[i] - b[i]) > 1e-6 then
			return false
		end
	end
	return true
end

-- What hideFrom has found and the backend hasn't heard of. Empty between frames.
local hidden: { Backend.Sprite } = {}
local hides = 0

-- Hides that, by a call of its own: a call for each pool is several for a few sprites.
local function hideFound(backend: Backend.Backend)
	if hides > 0 then
		(backend.hideAll :: any)(backend, hidden, hides)
		table.clear(hidden)
		hides = 0
	end
end

-- Whoever calls it calls hideFound after the last pool, or hands `hidden` to the backend's move.
local function hideFrom(self: SpriteFrame, pool: Pool, from: number, to: number)
	local backend = self.backend
	local hideAll = backend.hideAll
	for n = from, to do
		local slot = pool.slots[n]
		if slot.shown then
			slot.shown = false
			if hideAll == nil then
				backend:hide(slot.sprite)
			else
				hides += 1
				hidden[hides] = slot.sprite
			end
		end
	end
end

-- Shows a list that is kept, or leaves it as it is.
local function sameBox(a: { number }?, b: { number }): boolean
	return a ~= nil and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

local PLAIN = table.freeze({ 1, 0, 0, 0, 1, 0, 0, 0, 1 }) :: { number }

-- Lets go of the kept list that is n in the order.
local function forget(self: SpriteFrame, n: number)
	local key = table.remove(self.keptOrder, n)
	local kept = self.kept[key]
	kept.frame:destroy(true)
	if kept.standing ~= nil then
		table.insert(self.going, kept.standing)
	end
	self.kept[key] = nil
end

-- How many sprites a kept list has.
local function madeOf(kept: Kept): number
	return if kept.standing ~= nil then kept.standing.made else kept.frame.made
end

-- Shows a baked image on a level, over what it takes the place of, if that is still there.
local function baked(
	self: SpriteFrame,
	image: any,
	under: any?,
	x: number,
	y: number,
	level: number,
	width: number,
	height: number
)
	if clipped(self, "image", x, y, width, height, 0) then
		if under ~= nil then
			show(self, objectPool(self, under, 0, 0, 1, 1), x, y, level, 0, width, height, false, false, 0xffffff, 1)
		end
		show(self, objectPool(self, image, 0, 0, 1, 1), x, y, level, 0, width, height, false, false, 0xffffff, 1)
		self.levels:reach(level)
	end
end

local function keep(self: SpriteFrame, given: any)
	local levels = self.levels
	-- Those of one layer that follow each other lie side by side, on one level.
	if self.runLayer == nil or self.runLayer ~= given.layer then
		self.runLevel = levels:over(nil, given.layer)
		self.runLayer = given.layer or given
	end
	local base = self.runLevel
	local floors = self.options.floors
	if floors ~= nil and given.chunk ~= nil and self.transform == nil and floors:see(given, base) then
		return
	end
	local charts, transform = self.options.charts, self.transform
	if charts ~= nil and given.chunk ~= nil and transform ~= nil then
		local seen, image, x, y, width, height, under =
			charts:see(given, transform, if self.scissored then self.clip else self.box)
		if seen then
			if image ~= nil then
				baked(self, image, under, x, y, base, width, height)
			end
			return
		end
	end
	local sheets = self.options.sheets
	if sheets ~= nil and given.sheet ~= nil then
		local seen, placed = sheets:see(given, transform or PLAIN, if self.scissored then self.clip else self.box)
		if seen then
			for at = 1, #placed, 5 do
				local image = placed[at]
				baked(self, image, image.under, placed[at + 1], placed[at + 2], base, placed[at + 3], placed[at + 4])
			end
			return
		end
	end

	local key = given.spot or given
	local kept = self.kept[key]
	local ahead = self.options.ahead
	local stands = ahead ~= nil and type(given.spot) == "string" and transform == nil and not self.scissored
	if kept ~= nil and stands ~= (kept.standing ~= nil) then
		forget(self, table.find(self.keptOrder, key) :: number)
		kept = nil :: any
	end
	if kept == nil then
		kept = {
			frame = SpriteFrame.new(self.backend, {
				find = self.find,
				cell = self.levels.cell,
				shift = self.levels.shift,
				cropped = self.options.cropped,
				images = self.options.images,
				skinned = self.options.skinned,
				nameColor = self.options.nameColor,
			}),
			standing = if stands then Standing.new(self.backend) else nil,
			step = nil,
			base = 0,
			top = 0,
			seen = 0,
			hidden = true,
		}
		self.kept[key] = kept
		table.insert(self.keptOrder, key)
	end
	kept.seen = self.frame
	local standing = kept.standing
	if standing ~= nil then
		local seen, beside = self.box, self.beside
		local x, y = (seen[1] + seen[3]) / 2, (seen[2] + seen[4]) / 2
		if kept.step ~= given then
			kept.step = given
			standing:lay(base, x, y, function(): number
				kept.frame.standing = standing
				return kept.frame:showKept(given.list, 0, nil, nil, nil)
			end)
		else
			standing:rise(base, x, y)
		end
		kept.hidden = false
		levels:reach(base + standing.tall)
		local came: number?
		self.moves, self.ahead, came = standing:fill(
			seen[1] - beside,
			seen[2] - beside,
			seen[3] + beside,
			seen[4] + beside,
			self.ahead,
			self.moved,
			self.placements,
			self.moves,
			if self.jumped then self.left else nil
		)
		if came ~= nil then
			self.left -= came
		else
			self.left, self.pending = 0, true
		end
		local plates = self.plates
		if plates ~= nil then
			plates:see(standing)
		end
		return
	end
	local box = if given.spot == nil then self.box else nil
	local clip = if self.scissored then self.clip else nil
	if
		kept.hidden
		or kept.step ~= given
		or kept.base ~= base
		or not sameTransform(kept.transform, self.transform)
		or (box ~= nil and not sameBox(kept.box, box))
		or (if clip ~= nil then not sameBox(kept.clip, clip) else kept.clip ~= nil)
	then
		kept.hidden, kept.step, kept.base, kept.transform = false, given, base, self.transform
		kept.box = if box ~= nil then table.clone(box) else nil
		kept.clip = if clip ~= nil then table.clone(clip) else nil
		kept.top = kept.frame:showKept(given.list, base, self.transform, kept.box, kept.clip)
	end
	levels:reach(kept.top)
end

-- The alpha left of what is drawn into a buffer from command i on, by the shader that shows it after, and the width of
-- the edge it gets, in pixels.
local function fadeOf(self: SpriteFrame, list: any, i: number, target: any): (number, number)
	local fades, edges = self.options.fades, self.options.edges
	if fades == nil then
		return 1, 0
	end
	for n = i + 1, list.count - 1 do
		if list:kind(n) == list.BLIT and list:source(n).texture == target:getTexture() then
			local shader = list:source(n).shader
			return fades[shader] or 1, if edges ~= nil then edges[shader] or 0 else 0
		end
	end
	return 1, 0
end

-- How far the dark goes on around what a picture sees, in what it sees across: the camera can zoom out before there is another picture, and what
-- stands there, as the floor, would be bright.
local BEYOND = 2

-- The dark around a box in the middle of it.
local function beyond(
	self: SpriteFrame,
	level: number,
	x: number,
	y: number,
	width: number,
	height: number,
	packed: number,
	alpha: number
)
	local wide, high = width * BEYOND, height * BEYOND
	local pool = rectPool(self)
	for _, way in { -1, 1 } do
		show(
			self,
			pool,
			x,
			y + way * (height + high) / 2,
			level,
			0,
			width + wide * 2,
			high,
			false,
			false,
			packed,
			alpha
		)
		show(self, pool, x + way * (width + wide) / 2, y, level, 0, wide, height, false, false, packed, alpha)
	end
end

local function ambient(self: SpriteFrame, color: any, left: number, bottom: number, right: number, top: number)
	if color.a <= 0 then
		return
	end
	local cut = self.cut
	cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
	local level = levelsFor(self):over()
	local packed = bit32.bor(
		math.round(color.r * 255),
		bit32.lshift(math.round(color.g * 255), 8),
		bit32.lshift(math.round(color.b * 255), 16)
	)
	local lights = self.options.lights
	if lights ~= nil then
		local image, x, y, width, height = lights:shown()
		if image ~= nil then
			local pool = objectPool(self, image, 0, 0, 1, 1)
			show(self, pool, x, y, level, 0, width, height, false, false, 0xffffff, 1)
			beyond(self, level, x, y, width, height, packed, color.a)
			return
		end
	end
	local x, y = (left + right) / 2, (bottom + top) / 2
	local pool = rectPool(self)
	-- As far as the camera may go before the next frame.
	local more = self.beside * 2
	local width, height = right - left + more, top - bottom + more
	show(self, pool, x, y, level, 0, width, height, false, false, packed, color.a)
	if lights ~= nil then
		beyond(self, level, x, y, width, height, packed, color.a)
	end
end

-- "begin": what is drawn is a mask. "contents": what is drawn shows in the mask. "end": all is as it was.
local function stencil(self: SpriteFrame, what: string)
	local clip, mask = self.clip, self.mask
	if what == "begin" then
		if self.mode == "screen" then
			self.mode, self.masked = "mask", true
			self.before = if self.scissored then table.clone(clip) else nil
			mask[1], mask[2], mask[3], mask[4] = math.huge, math.huge, -math.huge, -math.huge
		end
	elseif not self.masked then
		return
	elseif what == "contents" then
		self.mode = "screen"
		local before = self.before or { -math.huge, -math.huge, math.huge, math.huge }
		clip[1], clip[2] = math.max(mask[1], before[1]), math.max(mask[2], before[2])
		clip[3], clip[4] = math.min(mask[3], before[3]), math.min(mask[4], before[4])
		self.scissored = true
	else
		local before = self.before
		self.mode, self.masked, self.before = "screen", false, nil
		self.scissored = before ~= nil
		if before ~= nil then
			clip[1], clip[2], clip[3], clip[4] = table.unpack(before)
		end
	end
end

-- Grows a stencil's mask by a sprite or a quad.
local function cover(self: SpriteFrame, list: any, i: number)
	local mask, m = self.mask, self.transform
	local function point(x: number, y: number)
		if m ~= nil then
			x, y = m[1] * x + m[4] * y + m[7], m[2] * x + m[5] * y + m[8]
		end
		mask[1], mask[2] = math.min(mask[1], x), math.min(mask[2], y)
		mask[3], mask[4] = math.max(mask[3], x), math.max(mask[4], y)
	end
	if list:kind(i) == list.QUAD then
		for n = 0, 3 do
			local x, y = list:corner(i, n)
			point(x, y)
		end
	else
		local x, y, width, height, rotation = list:rect(i)
		local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
		for _, side in { -0.5, 0.5 } do
			for _, other in { -0.5, 0.5 } do
				local dx, dy = side * width, other * height
				point(x + dx * cos - dy * sin, y + dx * sin + dy * cos)
			end
		end
	end
end

-- Shows the planets: the bodies, their air, and what is drawn over them.
local function scene(self: SpriteFrame, shown: any, left: number, bottom: number, right: number, top: number)
	local cut = self.cut
	cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
	if shown.frame ~= nil then
		local pool = poolOf(self, "\0scene", "rect", nil, 0, 0, 1, 1)
		pool.look.scene = shown.frame
		local x, y = (left + right) / 2, (bottom + top) / 2
		show(self, pool, x, y, levelsFor(self):over(), 0, right - left, top - bottom, false, false, 0xffffff, 1)
	end
	for _, air in shown.airs do
		local image = objectPool(self, air.image, 0, 0, 1, 1)
		show(self, image, air.x, air.y, levelsFor(self):over(), 0, air.width, air.height, false, false, 0xffffff, 1)
	end
	-- They are where they are on the screen already.
	local transform = self.transform
	self.transform, self.runLayer = nil, nil
	keep(self, { name = "list", list = shown.list, spot = shown.list, disposed = false })
	self.transform, self.runLayer = transform, nil
	levelsFor(self):over()
end

-- Heeds a step that says how what follows is drawn. Scissors are in pixels, from the bottom left of what is shown.
local function step(
	self: SpriteFrame,
	list: any,
	i: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
	pixels: number
)
	local kind, source = list:kind(i), list:source(i)
	if kind == list.TRANSFORM then
		local val = source.val
		local plain = val[1] == 1 and val[2] == 0 and val[4] == 0 and val[5] == 1 and val[7] == 0 and val[8] == 0
		self.inner = if plain then nil else val
		self.transform = after(self.outer, self.inner)
	elseif kind == list.PROJECTION then
		self.projection = source.val
		local port = self.viewport
		self.outer = projected(source.val, port[1], port[2], port[3], port[4])
		self.transform = after(self.outer, self.inner)
	elseif kind == list.STENCIL then
		stencil(self, source)
	elseif kind ~= list.CALL then
		-- A buffer as large as the screen was shown as it was drawn.
		local faded = kind == list.BLIT and self.options.fades ~= nil and self.options.fades[source.shader] ~= nil
		if not faded and self.onStep ~= nil then
			self.onStep(list, i)
		end
	elseif source.name == "list" then
		keep(self, source)
	elseif source.name == "scissor" then
		self.scissored = source.x ~= nil
		if self.scissored then
			local clip = self.clip
			clip[1], clip[2] = left + source.x / pixels, bottom + source.y / pixels
			clip[3], clip[4] = clip[1] + source.width / pixels, clip[2] + source.height / pixels
		end
	elseif source.name == "gl" and source.call == "viewport" then
		local port = self.viewport
		port[1], port[2] = left + source.x / pixels, bottom + source.y / pixels
		port[3], port[4] = source.width / pixels, source.height / pixels
	elseif self.options.scenes ~= nil and (source.name == "gl" or source.name == "mesh") then
		local x, y, width, height = table.unpack(self.viewport)
		local shown = (self.options.scenes :: Scenes):step(source, x, y, width, height)
		if shown ~= nil then
			scene(self, shown, x, y, x + width, y + height)
		end
	elseif source.name == "board" then
		if self.boards ~= nil then
			self.runLayer = nil
			self.boards:see(source, levelsFor(self):over(nil, source), left, bottom, right, top, pixels)
		end
	elseif source.name == "lightEnd" then
		ambient(self, source.ambient, left, bottom, right, top)
	elseif self.onStep ~= nil then
		self.onStep(list, i)
	end
end

-- Shows the plain shapes that were drawn into the buffer that ends, as one, and the edge around them.
local function shield(self: SpriteFrame)
	local width, fade, triangles = self.edge, self.fade, self.triangles
	self.edge = 0
	-- A field is one surface, of a few strips: half of it would be a patchwork.
	local still = self.left
	self.left = math.huge
	self.shields:fill(function(points: { number }, color: number)
		local x1, y1, x2, y2, x3, y3, x4, y4 = table.unpack(points)
		local rect = if #points == 8 then Shapes.rect(x1, y1, x2, y2, x3, y3, x4, y4) else nil
		if rect ~= nil then
			local shown, x, y, wide, high =
				clipped(self, "rect", rect.x, rect.y, rect.width, rect.height, rect.rotation % 360)
			if shown then
				plainRect(self, x, y, wide, high, rect.rotation, color, fade)
			end
			return
		end
		table.clear(triangles)
		local left, right, bottom, top = x1, x1, y1, y1
		for i = 3, #points, 2 do
			left, right = math.min(left, points[i]), math.max(right, points[i])
			bottom, top = math.min(bottom, points[i + 1]), math.max(top, points[i + 1])
			if i >= 5 then
				Shapes.triangle(triangles, x1, y1, points[i - 2], points[i - 1], points[i], points[i + 1])
			end
		end
		local level = levelsFor(self):place((left + right) / 2, (bottom + top) / 2, right - left, top - bottom, 0)
		local pool = poolOf(self, "\0triangle", "triangle", nil, 0, 0, 1, 1)
		for _, t in triangles do
			if clipped(self, "triangle", t.x, t.y, t.width, t.height, t.rotation) then
				show(self, pool, t.x, t.y, level, t.rotation % 360, t.width, t.height, false, t.flipped, color, fade)
			end
		end
	end)
	self.shields:draw(width, function(x: number, y: number, length: number, rotation: number, color: number)
		local shown, cx, cy, long, high = clipped(self, "rect", x, y, length, width, rotation)
		if shown then
			plainRect(self, cx, cy, long, high, rotation, color, 1)
		end
	end)
	levelsFor(self)
	self.left = still
end

-- How many lights to work out between two places to wait.
local LIGHTS = 16

-- Works out the lights that a list draws from its command i on, a "lightBegin", in a box and so far beside it. What is shown stays as it was. wait, if it is
-- there, is called wherever that can wait.
local function gather(
	self: SpriteFrame,
	list: any,
	i: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
	beside: number,
	wait: (() -> ())?
)
	local lights = self.options.lights
	self.lit = lights ~= nil and lights:begin(left, bottom, right, top, beside)
	if lights == nil or not self.lit then
		return
	end
	for n = i + 1, list.count - 1 do
		if wait ~= nil and (n - i) % LIGHTS == 0 then
			wait()
		end
		if list:kind(n) ~= list.CALL then
			lights:draw(list, n)
		elseif list:source(n).name == "lightEnd" then
			if wait ~= nil then
				wait()
			end
			lights:mix(list:source(n).ambient)
			return
		end
	end
end

-- Heeds a step that says what is drawn into. True if that is all there is to it.
local function target(self: SpriteFrame, list: any, i: number, pixels: number): boolean
	local source = list:source(i)
	local name = source.name
	if name == "bufferBegin" then
		table.insert(self.modes, self.mode)
		local images, background = self.options.images, self.options.background
		-- What was drawn into it is there.
		local had = self.again and images ~= nil and not images:isScreen(source.buffer)
		if not had and self.mode == "screen" and background ~= nil and background:begin(source.buffer) then
			self.mode = "background"
		elseif had or self.mode == "skip" or images == nil then
			self.mode = "skip"
		else
			self.mode = images:begin(source.buffer, source.clear, self.projection)
			if self.mode == "screen" then
				local wide: number
				self.fade, wide = fadeOf(self, list, i, source.buffer)
				self.edge = wide / pixels
				self.shields:clear()
			end
		end
	elseif name == "bufferEnd" then
		if self.mode == "draw" then
			(self.options.images :: Images):finish(source.buffer)
		elseif self.mode == "screen" and self.edge > 0 then
			shield(self)
		end
		self.fade = 1
		self.mode = (table.remove(self.modes) or "screen") :: Mode
	elseif name == "lightBegin" then
		table.insert(self.modes, self.mode)
		if self.mode ~= "screen" then
			self.lit = false
		elseif not self.lighted then
			local box = self.box
			gather(self, list, i, box[1], box[2], box[3], box[4], self.beside)
		end
		self.lighted = false
		self.mode = "skip"
	elseif name == "lightEnd" then
		if self.lit then
			(self.options.lights :: Lights):finish(self.later)
		end
		self.mode = (table.remove(self.modes) or "screen") :: Mode
		return self.mode ~= "screen"
	else
		return false
	end
	return true
end

-- A sprite's box after a transform. One that skews it, which nothing upstream does, leaves it its sides' lengths.
local function transformed(
	m: { number },
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number
): (number, number, number, number, number)
	local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
	if rotation == 0 then
		cos, sin = 1, 0
	end
	local ax, ay = m[1] * cos + m[4] * sin, m[2] * cos + m[5] * sin
	local bx, by = m[4] * cos - m[1] * sin, m[5] * cos - m[2] * sin
	local up = math.sqrt(bx * bx + by * by)
	if ax * by - ay * bx < 0 then
		up = -up
	end
	return m[1] * x + m[4] * y + m[7],
		m[2] * x + m[5] * y + m[8],
		width * math.sqrt(ax * ax + ay * ay),
		height * up,
		math.deg(math.atan2(ay, ax))
end

-- Takes from a list what its owners are, and where they were as they drew. The list gets the last one's tables for its next.
local function take(self: SpriteFrame, list: any)
	self.entityCount = list.owned
	self.entities, list.entities = list.entities, self.entities
	self.entityX, list.entityX = list.entityX, self.entityX
	self.entityY, list.entityY = list.entityY, self.entityY
	-- Those that are gone aren't held on to.
	for n = #self.entities, list.owned + 1, -1 do
		self.entities[n] = nil
	end
	for n = #self.ownedSlots, self.ownedCount + 1, -1 do
		self.ownedSlots[n], self.ownedBy[n] = nil :: any, nil :: any
	end
end

-- A frame doesn't have a kept list that stands somewhere: what is seen of it goes.
local function leave(self: SpriteFrame, standing: Standing.Standing)
	local box, beside = self.box, self.beside
	standing:leave(box[1] - beside, box[2] - beside, box[3] + beside, box[4] + beside)
end

-- Has what is shown go where its entities went, by glide's rules. Writes what is to be moved into these two, and returns how many that is.
local function go(
	self: SpriteFrame,
	xs: { number }?,
	ys: { number }?,
	keeps: any,
	moved: { Backend.Sprite },
	placements: { number }
): number
	local entities, fromX, fromY, still = self.entities, self.entityX, self.entityY, self.still
	local ways, ups = self.wentX, self.wentY
	local went = false
	local herd = self.herd
	local sole: { [number]: Herd.Slot } = if herd ~= nil then herd.sole else NONE
	local herdStill = if herd ~= nil then herd.still else 0
	local moves, at = 0, 0
	local turns = self.turns
	local turn = (self.turn + 1) % turns
	self.turn = turn
	for n = 1, self.entityCount do
		local x, y
		if turns > 1 and n % turns ~= turn then
			local entity = entities[n]
			if entity.mounts ~= nil and entity ~= keeps then
				ways[n], ups[n] = 0, 0
				continue
			end
		end
		if xs ~= nil and ys ~= nil then
			x, y = xs[n], ys[n]
		else
			local entity = entities[n]
			x, y = entity.x, entity.y
		end
		local slot = sole[n]
		if slot ~= nil then
			-- One of a large crowd stays where it is until it is far enough from there, and so does what lies over it.
			local dx, dy = x - slot.x, y - slot.y
			if (dx > herdStill or dx < -herdStill or dy > herdStill or dy < -herdStill) and (dx + dy) * 0 == 0 then
				slot.x, slot.y = x, y
				ways[n], ups[n], went = x - fromX[n], y - fromY[n], true
				fromX[n], fromY[n] = x, y
				moves += 1
				moved[moves] = slot.sprite
				placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] =
					x, y, slot.level, slot.rotation
				at += 4
			else
				ways[n], ups[n] = 0, 0
			end
			continue
		end
		local dx, dy = x - fromX[n], y - fromY[n]
		if dx > still or dx < -still or dy > still or dy < -still then
			ways[n], ups[n], went = dx, dy, true
			-- They are there now. One that went less is still where it was: many small steps are a way too.
			fromX[n], fromY[n] = x, y
		else
			ways[n], ups[n] = 0, 0
		end
	end
	if herd ~= nil and herd.casts > 0 and turn == 0 then
		local before = moves
		moves = herd:glide(entities, xs, ys, moved, placements, moves)
		at, went = moves * 4, went or moves > before
	end
	if not went then
		return moves
	end
	local slots, by = self.ownedSlots, self.ownedBy
	for _, shot in self.shotOrder do
		local dx, dy = ways[shot.owner] or 0, ups[shot.owner] or 0
		if (dx ~= 0 or dy ~= 0) and (dx + dy) * 0 == 0 then
			shot.x += dx
			shot.y += dy
			for _, slot in shot.slots do
				local x, y = slot.x + dx, slot.y + dy
				slot.x, slot.y = x, y
				moves += 1
				moved[moves] = slot.sprite
				placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] =
					x, y, slot.level, slot.rotation
				at += 4
			end
		end
	end
	for n = 1, self.ownedCount do
		local owner = by[n]
		local dx, dy = ways[owner], ups[owner]
		if (dx ~= 0 or dy ~= 0) and (dx + dy) * 0 == 0 then
			local slot = slots[n]
			local x, y = slot.x + dx, slot.y + dy
			slot.x, slot.y = x, y
			if slot.places ~= nil then
				fileAt(slot, slot.places)
			end
			moves += 1
			moved[moves] = slot.sprite
			placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] =
				x, y, slot.level, slot.rotation
			at += 4
		end
	end
	return moves
end

-- Four numbers of each: where a sprite is, its level and its turn.
local PLACE = 4

-- Notes the picture that is shown, before the next one is worked out.
local function begin(self: SpriteFrame, list: any, later: LaidDown.LaidDown)
	local old: Old = self.spareOld
		or {
			to = {},
			x = {},
			y = {},
			still = {},
			goes = {},
			went = {},
			count = 0,
			slots = {},
			owners = {},
			places = {},
			casts = 0,
			offX = {},
			offY = {},
			castWent = {},
			moved = {},
			placements = {},
			sent = {},
		}
	self.spareOld, self.old, self.later = old, old, later
	local numbers: { [any]: number } = {}
	for n = 1, list.owned do
		numbers[list.entities[n]] = n
	end
	local herd = self.herd
	local sole: { [number]: Herd.Slot } = if herd ~= nil then herd.sole else NONE
	for n = 1, self.entityCount do
		old.to[n] = numbers[self.entities[n]] or 0
		local slot = sole[n]
		if slot ~= nil then
			-- One of a large crowd isn't told of a way that is short, so where it is shown is what counts.
			old.x[n], old.y[n], old.still[n] = slot.x, slot.y, (herd :: Herd.Herd).still
		else
			old.x[n], old.y[n], old.still[n] = self.entityX[n], self.entityY[n], self.still
		end
		old.goes[n], old.went[n] = false, false
	end
	local slots, owners, places, count = old.slots, old.owners, old.places, 0
	local function note(slot: any, owner: number)
		local at = count * PLACE
		count += 1
		slots[count], owners[count] = slot, owner
		places[at + 1], places[at + 2], places[at + 3], places[at + 4] = slot.x, slot.y, slot.level, slot.rotation
	end
	for n = 1, self.ownedCount do
		note(self.ownedSlots[n], self.ownedBy[n])
	end
	for _, shot in self.shotOrder do
		if shot.owner ~= 0 then
			for _, slot in shot.slots do
				note(slot, shot.owner)
			end
		end
	end
	for n, slot in sole do
		note(slot, n)
		places[count * PLACE - 3], places[count * PLACE - 2] = self.entityX[n], self.entityY[n]
	end
	old.casts = count
	if herd ~= nil then
		for n = 1, herd.casts do
			local slot = herd.cast[n]
			note(slot, herd.castBy[n])
			old.offX[n], old.offY[n], old.castWent[n] = slot.offX, slot.offY, false
		end
	end
	old.count = count
	later:hold()
end

-- The same as glide, for the picture that is shown while the next one is worked out. The places are the new list's entities' then. One that isn't in that
-- stays where it is until it goes.
local function glideOld(self: SpriteFrame, old: Old, xs: { number }?, ys: { number }?, keeps: any)
	local entities, turns, some = self.entities, self.turns, false
	local turn = (self.turn + 1) % turns
	self.turn = turn
	local to, atX, atY, stills, goes = old.to, old.x, old.y, old.still, old.goes
	for n = 1, self.entityCount do
		goes[n] = false
		local entity = entities[n]
		if n % turns ~= turn and entity.mounts ~= nil and entity ~= keeps then
			continue
		end
		local x, y = entity.x, entity.y
		if xs ~= nil and ys ~= nil then
			local number = to[n]
			if number == 0 then
				continue
			end
			x, y = xs[number], ys[number]
		end
		local dx, dy, still = x - atX[n], y - atY[n], stills[n]
		if (dx > still or dx < -still or dy > still or dy < -still) and (dx + dy) * 0 == 0 then
			atX[n], atY[n], goes[n], old.went[n], some = x, y, true, true, true
		end
	end
	local fromX, fromY, owners, places = self.entityX, self.entityY, old.owners, old.places
	local moved, placements, moves, at = old.moved, old.placements, 0, 0
	for n = 1, if some then old.casts else 0 do
		local owner = owners[n]
		if goes[owner] then
			local from = (n - 1) * PLACE
			moves += 1
			moved[moves] = old.slots[n].sprite
			placements[at + 1], placements[at + 2] =
				places[from + 1] + atX[owner] - fromX[owner], places[from + 2] + atY[owner] - fromY[owner]
			placements[at + 3], placements[at + 4] = places[from + 3], places[from + 4]
			at += PLACE
		end
	end
	local herd = self.herd
	if herd ~= nil and turn == 0 then
		local still = herd.castStill
		for n = 1, old.count - old.casts do
			local owner, from = owners[old.casts + n], (old.casts + n - 1) * PLACE
			local x, y = entities[owner].x, entities[owner].y
			if xs ~= nil and ys ~= nil then
				local number = to[owner]
				if number == 0 then
					continue
				end
				x, y = xs[number], ys[number]
			end
			x += old.offX[n]
			y += old.offY[n]
			local dx, dy = x - places[from + 1], y - places[from + 2]
			if (dx > still or dx < -still or dy > still or dy < -still) and (dx + dy) * 0 == 0 then
				places[from + 1], places[from + 2], old.castWent[n] = x, y, true
				moves += 1
				moved[moves] = old.slots[old.casts + n].sprite
				table.move(places, from + 1, from + PLACE, at + 1, placements)
				at += PLACE
			end
		end
	end
	if moves == 0 then
		return
	end
	local later = self.later
	local move = if later ~= nil then later:now(self.backend, "move") else self.backend.move
	move(self.backend, moved, placements, moves)
end

-- Sends the new picture where it belongs, all in one call: what its entities own to where those are by now, the rest to where it was drawn, and what
-- the last one had elsewhere since then and nothing of this one moves, back to its place.
local function arrive(self: SpriteFrame, list: any, later: LaidDown.LaidDown)
	local old = self.old :: Old
	local moved, placements, sent, herd = old.moved, old.placements, old.sent, self.herd
	table.clear(sent)
	if herd ~= nil then
		herd:absent(self.frame)
	end
	-- Whose each of the last one's was, before the list's are this one's.
	local went = old.went
	take(self, list)
	local turns = self.turns
	self.turns = 1
	local xs, ys = later.places()
	local moves = go(self, xs, ys, nil, moved, placements)
	self.turns = turns
	for n = 1, moves do
		sent[moved[n]] = true
	end
	local function add(sprites: { Backend.Sprite }, places: { number }, count: number)
		for n = 1, count do
			local sprite = sprites[n]
			if sent[sprite] == nil then
				sent[sprite] = true
				table.move(places, n * PLACE - 3, n * PLACE, moves * PLACE + 1, placements)
				moves += 1
				moved[moves] = sprite
			end
		end
	end
	add(self.moved, self.placements, self.moves)
	if herd ~= nil then
		add(herd.moved, herd.placements, herd.moves)
		herd.moves = 0
	end
	for n = 1, old.count do
		local slot = old.slots[n]
		-- One of a unit's that is alone (Herd) says so by its unit, and is hidden after this if that is gone.
		local gone = if n > old.casts then old.castWent[n - old.casts] else went[old.owners[n]]
		if gone and slot.shown ~= false and sent[slot.sprite] == nil then
			sent[slot.sprite] = true
			local at = moves * PLACE
			placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] =
				slot.x, slot.y, slot.level, slot.rotation
			moves += 1
			moved[moves] = slot.sprite
		end
	end
	if moves > 0 or hides > 0 then
		self.backend:move(moved, placements, moves, hidden, hides)
		table.clear(hidden)
		hides = 0
	end
	-- They hold nothing that may be gone by the next.
	table.clear(old.slots)
	table.clear(sent)
end

-- One that was begun and didn't come to its end, as its frame failed: what it told is done, and the next one goes on from there.
local function abandon(self: SpriteFrame)
	local later = self.later
	if later ~= nil then
		self.later = nil
		later:lay()
		local herd, old = self.herd, self.old
		if old ~= nil then
			-- The last one's went on, and are where this one has them from now on.
			local moves = 0
			for n = 1, old.count do
				local slot = old.slots[n]
				if slot.shown ~= false then
					local at = moves * PLACE
					old.placements[at + 1], old.placements[at + 2] = slot.x, slot.y
					old.placements[at + 3], old.placements[at + 4] = slot.level, slot.rotation
					moves += 1
					old.moved[moves] = slot.sprite
				end
			end
			if moves > 0 then
				self.backend:move(old.moved, old.placements, moves)
			end
		end
		if self.moves > 0 then
			self.backend:move(self.moved, self.placements, self.moves)
		end
		if herd ~= nil and herd.moves > 0 then
			self.backend:move(herd.moved, herd.placements, herd.moves)
			herd.moves = 0
		end
	end
	self.old = nil
end

-- Shows a finished draw list: what lies in the box from (left, bottom) to (right, top), in the list's units. pixels is
-- how many of the screen's go to a unit, which scissors are in: 1 if it's left out. beside is how far outside that box
-- sprites are shown too. With later, it is worked out in slices, and laid down once it is all there. What was shown before glides on meanwhile, as the
-- places are those of the new list's entities from here on. A world's first picture and one after a jump aren't: nothing is there that could stay.
function SpriteFrame.show(
	self: SpriteFrame,
	list: any,
	left: number,
	bottom: number,
	right: number,
	top: number,
	pixels: number?,
	beside: number?,
	later: LaidDown.LaidDown?
)
	abandon(self)
	self.frame += 1
	self.beside = beside or 0
	if self.again then
		-- What its owners are.
		self.entities, list.entities = list.entities, self.entities
		self.entityX, list.entityX = list.entityX, self.entityX
		self.entityY, list.entityY = list.entityY, self.entityY
	end
	-- The first frame of a world makes all of it: nobody plays yet, and nothing of it is left to do while they do.
	self.ahead = if self.first then math.huge else self.options.ahead or 0
	local box, comes = self.box, self.comes
	if (comes == nil or self.first) and not self.paced then
		self.jumped = false
	elseif
		self.paced
		-- To where less than half of what is seen was seen before.
		or math.abs(left + right - box[1] - box[3]) > right - left
		or math.abs(bottom + top - box[2] - box[4]) > top - bottom
	then
		self.jumped = true
	end
	self.left, self.pending = math.huge, false
	if self.jumped then
		-- Nothing beside it meanwhile.
		self.left, self.ahead = comes :: number, 0
	elseif not self.first and self.bursts ~= nil then
		self.left = self.bursts
	end
	local begins = self.first
	self.first = false
	local still = self.options.still
	if still ~= nil then
		-- A corner is half the width and the height from the middle at most.
		self.still = still / (pixels or 1)
		self.stillTurn = math.deg(self.still) * 2
	end
	if later ~= nil and not begins and not self.jumped and not self.again then
		begin(self, list, later)
	end
	self:draw(list, left, bottom, right, top, pixels or 1, 0, nil)
	self.jumped = self.jumped and self.pending
	if self.old ~= nil then
		-- That was taken over as it was laid down.
		self.old = nil
	else
		take(self, list)
	end

	-- The kept lists that weren't in it.
	local order = self.keptOrder
	local here, waiting = 0, 0
	-- Which of them left first.
	local first: number? = nil
	for n = #order, 1, -1 do
		local kept = self.kept[order[n]]
		if kept.seen ~= self.frame and kept.standing ~= nil then
			kept.hidden = true
			leave(self, kept.standing)
		elseif kept.seen ~= self.frame and not kept.hidden then
			kept.hidden = true
			kept.frame:hide()
		end
		if self.frame - kept.seen > self.keep then
			forget(self, n)
			first = if first ~= nil then first - 1 else nil
		elseif kept.hidden then
			waiting += madeOf(kept)
			if madeOf(kept) > 0 and (first == nil or kept.seen < self.kept[order[first]].seen) then
				first = n
			end
		else
			here += madeOf(kept)
		end
	end
	if self.boards ~= nil then
		self.boards:finish()
	end
	local most = self.options.waiting
	if first ~= nil and most ~= nil and waiting > math.max(most, here) then
		-- One a frame is as fast as they leave.
		forget(self, first)
	end
	if #self.going > 0 then
		for _, standing in self.going do
			leave(self, standing)
		end
		if self.going[1]:release(self.options.ahead or math.huge) then
			table.remove(self.going, 1)
		end
	end
	local finish = self.backend.finish
	if finish ~= nil then
		finish(self.backend)
	end
	self.lighted = false
end

-- Works out the lights of a finished list that sees such a box and so far beside it, which show then shows. What is shown now stays as it is, so this can wait
-- (Breaks.slice), and showing the world, which can't, is that much shorter.
function SpriteFrame.light(
	self: SpriteFrame,
	list: any,
	left: number,
	bottom: number,
	right: number,
	top: number,
	beside: number,
	wait: (() -> ())?
)
	self.lighted = false
	local depth = 0
	for i = 0, list.count - 1 do
		if list:kind(i) == list.CALL then
			local name = list:source(i).name
			if name == "bufferBegin" then
				depth += 1
			elseif name == "bufferEnd" then
				depth -= 1
			elseif name == "lightBegin" and depth == 0 then
				gather(self, list, i, left, bottom, right, top, beside, wait)
				self.lighted = true
				return
			end
		end
	end
end

-- For a frame that draws nothing: each sprite of the last one's that an entity owns goes as far as the entity went since it
-- drew it. It keeps its level, its turn and its look. xs and ys: where the entities are to be shown, by their numbers in the
-- list, if that isn't where they are (Glides). With `turns`, in a crowd, a unit goes in one of so many frames, as far as it went in all of them, and what
-- else there is, as a bullet, in each. keeps: the player's own, which goes in each too.
function SpriteFrame.glide(self: SpriteFrame, xs: { number }?, ys: { number }?, keeps: any)
	if self.old ~= nil then
		glideOld(self, self.old, xs, ys, keeps)
		return
	end
	local moves = go(self, xs, ys, keeps, self.moved, self.placements)
	if moves > 0 then
		self.backend:move(self.moved, self.placements, moves)
	end
end

-- Shows a list that is kept, over a level: all of it, or what is in a box (left, bottom, right, top), cut to the scissor
-- if there is one. Returns the highest level in it.
function SpriteFrame.showKept(
	self: SpriteFrame,
	list: any,
	base: number,
	transform: { number }?,
	box: { number }?,
	clip: { number }?
): number
	if list.packed ~= nil then
		list = list:open()
	end
	if box ~= nil then
		self:draw(list, box[1], box[2], box[3], box[4], 1, base, transform, clip)
	else
		self:draw(list, -math.huge, -math.huge, math.huge, math.huge, 1, base, transform, clip)
	end
	return self.levels.top
end

-- Heeds only what a finished list draws into buffers. The rest of it isn't shown.
function SpriteFrame.buffers(self: SpriteFrame, list: any)
	self.mode = "screen"
	table.clear(self.modes)
	local rest = self.options.rest
	for i = 0, list.count - 1 do
		if rest ~= nil and i % REST == REST - 1 then
			rest()
		end
		local kind = list:kind(i)
		local name = if kind == list.CALL then list:source(i).name else nil
		if name == "bufferBegin" or name == "bufferEnd" then
			target(self, list, i, 1)
		else
			if self.mode == "draw" then
				(self.options.images :: Images):draw(list, i)
			elseif self.mode == "background" and kind == list.CALL then
				(self.options.background :: Background):step(list:source(i))
			end
			if kind == list.PROJECTION then
				self.projection = list:source(i).val
			end
		end
	end
end

-- Gives back all that a picture moves.
local function emptyShot(self: SpriteFrame, shot: Shot)
	local group = shot.group
	if group ~= nil then
		(self.backend :: any):dropGroup(group)
		shot.group = nil
		shot.slots[1].shown = false
	else
		for n, slot in shot.slots do
			giveBack(self, shot.pools[n], slot)
		end
	end
	table.clear(shot.slots)
	table.clear(shot.pools)
end

-- Gives back what the pictures have that weren't in this frame, or all, and hides what went back.
local function dropShots(self: SpriteFrame, all: boolean?)
	local order = self.shotOrder
	local count = #order
	for n = count, 1, -1 do
		local shot = order[n]
		if all or shot.seen ~= self.frame then
			emptyShot(self, shot)
			self.shots[shot.picture] = nil
			order[n] = order[count]
			order[count] = nil :: any
			count -= 1
		end
	end
	local leaving = self.leaving
	if #leaving > 0 then
		local backend, hideAll = self.backend, self.backend.hideAll
		if hideAll ~= nil then
			hideAll(backend, leaving, #leaving)
		else
			for _, sprite in leaving do
				backend:hide(sprite)
			end
		end
		table.clear(leaving)
	end
end

-- Hides everything, for a while.
function SpriteFrame.hide(self: SpriteFrame)
	abandon(self)
	dropShots(self, true)
	for _, pool in self.order do
		hideFrom(self, pool, 1, pool.used)
	end
	hideFound(self.backend)
end

-- Shows an image as a texture's part has it.
function SpriteFrame.image(
	self: SpriteFrame,
	shown: Shown,
	texture: any,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number
)
	local pool = shown.pool
	if pool == nil then
		return
	end
	if shown.grown and not self.scissored then
		width, height = math.abs(width), math.abs(height)
		local level = levelsFor(self):place(x, y, width, height, rotation)
		local moveX = shown.moveX * width * (if flipX then -1 else 1)
		local moveY = shown.moveY * height * (if flipY then -1 else 1)
		if rotation ~= 0 then
			local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
			moveX, moveY = moveX * cos - moveY * sin, moveX * sin + moveY * cos
		end
		width, height = width * shown.growX, height * shown.growY
		show(self, pool, x + moveX, y + moveY, level, rotation, width, height, flipX, flipY, color, alpha)
		return
	end
	if shown.grown then
		-- A scissor cuts the part, so the part it is.
		pool = imagePool(self, nameOf(texture), shown.u, shown.v, shown.u2, shown.v2)
	end
	if pool.look.kind ~= "image" then
		flipX, flipY = false, false
	end
	local any_: boolean
	any_, x, y, width, height = clipped(self, pool.look.kind, x, y, math.abs(width), math.abs(height), rotation)
	if any_ and pool == self.rects then
		plainRect(self, x, y, width, height, rotation, color, alpha)
	elseif any_ then
		local level = levelsFor(self):place(x, y, width, height, rotation)
		show(self, pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
	end
end

-- What a region that is drawn around x and y looks like: the look of its sprite, that one's middle, size and turn, and whether it is
-- mirrored, as `image` shows it.
function SpriteFrame.resolve(
	self: SpriteFrame,
	region: any,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number
): (Backend.Look, number, number, number, number, number, boolean, boolean)
	local texture = region.texture
	local shown = shownOf(self, texture, region.u, region.v, region.u2, region.v2)
	local flipX, flipY = (width < 0) ~= (region.u2 < region.u), (height < 0) ~= (region.v2 < region.v)
	width, height, rotation = math.abs(width), math.abs(height), rotation % 360
	local look = (shown.pool :: Pool).look
	if shown.sliding then
		-- Whoever asks keeps it.
		look = { kind = "image", image = shown.image, u = shown.u, v = shown.v, u2 = shown.u2, v2 = shown.v2 }
	end
	if shown.grown then
		local moveX = shown.moveX * width * (if flipX then -1 else 1)
		local moveY = shown.moveY * height * (if flipY then -1 else 1)
		local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
		x += moveX * cos - moveY * sin
		y += moveX * sin + moveY * cos
		width, height = width * shown.growX, height * shown.growY
	elseif look.kind ~= "image" then
		flipX, flipY = false, false
	end
	return look, x, y, width, height, rotation, flipX, flipY
end

-- Shows a sprite's white shape, in a color. sliding: only the part that was asked for last.
function SpriteFrame.over(
	self: SpriteFrame,
	white: any,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number,
	sliding: boolean?
)
	width, height = math.abs(width), math.abs(height)
	if clipped(self, "image", x, y, width, height, rotation) then
		local level = levelsFor(self):place(x, y, width, height, rotation)
		local pool = objectPool(self, white, 0, 0, 1, 1, nil, sliding)
		show(self, pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
	end
end

-- What shows a region's white image, or nil: it isn't there yet, or can't be had.
function SpriteFrame.whitened(self: SpriteFrame, region: any): Backend.Look?
	local whites, texture = self.options.whites, region.texture
	if whites == nil then
		return nil
	end
	local shown = shownOf(self, texture, region.u, region.v, region.u2, region.v2)
	if shown.sliding or (shown.pool :: Pool).look.kind ~= "image" then
		return nil
	end
	local white = whites:get(nameOf(texture), shown.u, shown.v, shown.u2, shown.v2)
	return if white ~= nil then objectPool(self, white, 0, 0, 1, 1).look else nil
end

-- Shows a sprite as nearly as can be as upstream's shader for what is being made does. False if it is another shader.
function SpriteFrame.shaded(
	self: SpriteFrame,
	shader: any,
	shown: Shown,
	texture: any,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number
): boolean
	if shader.name == "unitbuild" then
		-- A unit in a factory: its shape in the shader's color, but for a band that goes over it, where it fades in.
		self:image(shown, texture, x, y, width, height, rotation, flipX, flipY, color, alpha * shader.progress)
		local whites = self.options.whites
		local white = if whites ~= nil then whites:get(nameOf(texture), shown.u, shown.v, shown.u2, shown.v2) else nil
		local own = shader.color
		local much = alpha * math.min(1, own.a) * OUTSIDE_BAND
		if white ~= nil and much > 0 then
			local packed = bit32.bor(
				math.round(own.r * bit32.extract(color, 0, 8)),
				bit32.lshift(math.round(own.g * bit32.extract(color, 8, 8)), 8),
				bit32.lshift(math.round(own.b * bit32.extract(color, 16, 8)), 16)
			)
			self:over(white, x, y, width, height, rotation, flipX, flipY, packed, much)
		end
		return true
	elseif shader.name == "blockbuild" then
		-- A block that is being built comes in from its corners, inside a dashed border in the sprite's color. Here it
		-- fades in.
		local whole = self.fade * shader.alpha
		if shader.progress > 0 then
			self:image(
				shown,
				texture,
				x,
				y,
				width,
				height,
				rotation,
				flipX,
				flipY,
				0xffffff,
				whole * math.min(1, shader.progress)
			)
		end
		local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
		local right, up = math.abs(width) / 2, math.abs(height) / 2
		local function side(left: number, bottom: number, far: number, top: number)
			local function corner(dx: number, dy: number): (number, number)
				return x + dx * cos - dy * sin, y + dx * sin + dy * cos
			end
			local x1, y1 = corner(left, bottom)
			local x2, y2 = corner(left, top)
			local x3, y3 = corner(far, top)
			local x4, y4 = corner(far, bottom)
			self:shape(x1, y1, x2, y2, x3, y3, x4, y4, color, whole * DASHED, false)
		end
		-- Around it, so that each is near the one before it: then they lie on one level, however large the block is (piece).
		side(-right, -up, right, -up + BORDER)
		side(right - BORDER, -up + BORDER, right, up - BORDER)
		side(-right, up - BORDER, right, up)
		side(-right, -up + BORDER, -right + BORDER, up - BORDER)
		return true
	end
	return false
end

-- How many quads from command i on make a disc: each from the middle over two sides of it, in the middle's color there
-- and in the edge's elsewhere. 0 if they don't.
local function discAt(list: any, i: number): number
	local x, y, color = list:corner(i, 0)
	local firstX, firstY, edge, u, v = list:corner(i, 1)
	if edge == color then
		return 0
	end
	local atX, atY, mix = firstX, firstY, list:mixColor(i)
	for n = i, list.count - 1 do
		if list:kind(n) ~= list.QUAD or list:mixColor(n) ~= mix then
			return 0
		end
		local x1, y1, c1 = list:corner(n, 0)
		local x2, y2, c2 = list:corner(n, 1)
		local _, _, c3, u3, v3 = list:corner(n, 2)
		local x4, y4, c4 = list:corner(n, 3)
		if
			(x1 ~= x or y1 ~= y or c1 ~= color or c2 ~= edge or c3 ~= edge or c4 ~= edge or u3 ~= u or v3 ~= v)
			or math.abs(x2 - atX) > AROUND
			or math.abs(y2 - atY) > AROUND
		then
			return 0
		end
		atX, atY = x4, y4
		if math.abs(atX - firstX) <= AROUND and math.abs(atY - firstY) <= AROUND then
			return if n - i >= 2 then n - i + 1 else 0
		end
	end
	return 0
end

-- Shows a disc of count quads as one image, or two if neither its middle nor its edge is clear. False if it can't.
local function disc(self: SpriteFrame, discs: Discs, list: any, i: number, count: number): boolean
	local x, y, middle = list:corner(i, 0)
	local edgeX, edgeY, edge = list:corner(i, 1)
	local m = self.transform
	if m ~= nil then
		x, y = m[1] * x + m[4] * y + m[7], m[2] * x + m[5] * y + m[8]
		edgeX, edgeY = m[1] * edgeX + m[4] * edgeY + m[7], m[2] * edgeX + m[5] * edgeY + m[8]
	end
	local size = 2 * math.sqrt((edgeX - x) ^ 2 + (edgeY - y) ^ 2)
	if not finite(x, y, size, 0, 0) then
		return false
	end
	local rim, core = discs:get("rim"), discs:get("core")
	if rim == nil or core == nil then
		return false
	end
	self.past = i + count
	for _, part in { { image = core, color = middle }, { image = rim, color = edge } } do
		local color, alpha = tint(list, part.color, list:mixColor(i))
		alpha *= self.fade
		if alpha > 0 and clipped(self, "image", x, y, size, size, 0) then
			local level = levelsFor(self):place(x, y, size, size, 0)
			local pool = objectPool(self, part.image, 0, 0, 1, 1)
			show(self, pool, x, y, level, 0, size, size, false, false, color, alpha)
		end
	end
	return true
end

-- How many quads from command i on make a ring (Lines.circle) whose line is wider than its radius, as each that grows
-- begins: every one crosses itself in the middle, and they fill all of it. Its middle and its radius too. 0 if they don't.
local function dotAt(list: any, i: number): (number, number, number, number)
	local data, order = list.data, list.order
	local at = order[i + 1] * STRIDE
	local x1, y1, x2, y2 =
		readf32(data, at + 12), readf32(data, at + 16), readf32(data, at + 32), readf32(data, at + 36)
	local x3, y3, x4, y4 =
		readf32(data, at + 52), readf32(data, at + 56), readf32(data, at + 72), readf32(data, at + 76)
	local ux, uy, vx, vy = x2 - x1, y2 - y1, x3 - x4, y3 - y4
	if not (ux * vx + uy * vy < 0) then
		return 0, 0, 0, 0
	end
	local color, mix = readu32(data, at + 20), readu32(data, at + 8)
	-- Its sides are as long as they are far from the middle.
	local inner, outer = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
	local part = inner / (inner + outer)
	local x, y = x1 + (x4 - x1) * part, y1 + (y4 - y1) * part
	local far, near = math.sqrt((x4 - x) ^ 2 + (y4 - y) ^ 2), math.sqrt((x1 - x) ^ 2 + (y1 - y) ^ 2)
	local innerX, innerY, outerX, outerY = x1, y1, x4, y4
	for n = i, list.count - 1 do
		at = order[n + 1] * STRIDE
		if
			readu8(data, at) ~= list.QUAD
			or readu32(data, at + 8) ~= mix
			or readu32(data, at + 20) ~= color
			or readu32(data, at + 40) ~= color
			or readu32(data, at + 60) ~= color
			or readu32(data, at + 80) ~= color
			or math.abs(readf32(data, at + 12) - innerX) > AROUND
			or math.abs(readf32(data, at + 16) - innerY) > AROUND
			or math.abs(readf32(data, at + 72) - outerX) > AROUND
			or math.abs(readf32(data, at + 76) - outerY) > AROUND
		then
			return 0, 0, 0, 0
		end
		innerX, innerY = readf32(data, at + 32), readf32(data, at + 36)
		outerX, outerY = readf32(data, at + 52), readf32(data, at + 56)
		if math.abs(math.sqrt((outerX - x) ^ 2 + (outerY - y) ^ 2) - far) > AROUND then
			return 0, 0, 0, 0
		end
		if
			n - i >= LEAST_SIDES - 1
			and math.abs(outerX - x4) <= AROUND
			and math.abs(outerY - y4) <= AROUND
			and math.abs(innerX - x1) <= AROUND
			and math.abs(innerY - y1) <= AROUND
		then
			return n - i + 1, x, y, if far > near then far else near
		end
	end
	return 0, 0, 0, 0
end

-- Shows a ring that is still a dot as one image, in place of four triangles for each side. False if this isn't one.
local function dot(
	self: SpriteFrame,
	list: any,
	i: number,
	outside: (number, number, number, number) -> boolean
): boolean
	local circle = self.options.circle
	-- What is a little clear is clearer where the sides cover each other.
	if circle == nil or self.transform ~= nil or self.edge > 0 or self.fade < 1 then
		return false
	end
	local count, x, y, radius = dotAt(list, i)
	if count == 0 then
		return false
	end
	local _, _, packed = list:corner(i, 0)
	local color, alpha = tint(list, packed, list:mixColor(i))
	local region = circle()
	if alpha < SOLID or region == nil or not finite(x, y, radius, 0, 0) then
		return false
	end
	self.past = i + count
	-- As wide as the polygon, between its corners and its sides.
	local size = radius * (1 + math.cos(math.pi / count))
	if not outside(x, y, size, size) then
		local shown = shownOf(self, region.texture, region.u, region.v, region.u2, region.v2)
		self:image(shown, region.texture, x, y, size, size, 0, false, false, color, alpha)
	end
	return true
end

type Run = (
	self: SpriteFrame,
	list: any,
	left: number,
	bottom: number,
	right: number,
	top: number,
	pixels: number
) -> ()
local run: Run
local sliced: (any, any, number, (number, number, number, number) -> boolean) -> boolean
-- The same for a text, below that.
local written: (any, any, number, (number, number, number, number) -> boolean) -> number

-- Has a picture's items be one in the backend: a box around them all, whose middle moves. False if one of them can't be in one.
local function groupShot(self: SpriteFrame, shot: Shot): boolean
	local backend: any = self.backend
	if shot.count < 2 or not backend.createGroup or shot.picture.loose then
		return false
	end
	local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
	for n = 1, shot.count do
		local item = shot.items[n]
		local look = item.pool.look
		if (look.kind ~= "image" and look.kind ~= "rect") or look.repeats or look.scene ~= nil then
			return false
		end
		local angle = math.rad(item.rotation)
		local cos, sin = math.abs(math.cos(angle)), math.abs(math.sin(angle))
		local halfX = (cos * item.width + sin * item.height) / 2
		local halfY = (sin * item.width + cos * item.height) / 2
		left, right = math.min(left, item.x - halfX), math.max(right, item.x + halfX)
		bottom, top = math.min(bottom, item.y - halfY), math.max(top, item.y + halfY)
	end
	if shot.group == nil then
		emptyShot(self, shot)
		shot.group = backend:createGroup()
		shot.slots[1] = slotOf(shot.group, GROUP)
	end
	local group, x, y = shot.group, (left + right) / 2, (bottom + top) / 2
	backend:sizeGroup(group, right - left, top - bottom, shot.count)
	for n = 1, shot.count do
		local item = shot.items[n]
		backend:setInGroup(
			group,
			n,
			item.pool.look,
			item.x - x,
			item.y - y,
			item.rotation,
			item.width,
			item.height,
			item.flipX,
			item.flipY
		)
		backend:colorInGroup(group, n, item.color, item.alpha)
	end
	local places = shot.places
	places[1], places[2], places[3], places[4] = x, y, 0, 0
	shot.tall = 1
	return true
end

-- Has a picture's sprites show what it has now.
local function fillShot(self: SpriteFrame, shot: Shot)
	local picture = shot.picture
	local past = self.past
	self.into, self.levels, self.past = shot, self.innerLevels, 0
	self.levels:clear()
	shot.count = 0
	run(self, picture, -math.huge, -math.huge, math.huge, math.huge, 1)
	self.into, self.levels, self.past = nil, self.outerLevels, past
	shot.version, shot.tone = picture.version, picture.tone
	shot.tall, shot.level = self.innerLevels.top, 0
	if groupShot(self, shot) then
		return
	elseif shot.group ~= nil then
		emptyShot(self, shot)
	end
	local backend, places = self.backend, shot.places
	for n = 1, shot.count do
		local item = shot.items[n]
		local pool, slot = item.pool, shot.slots[n]
		if slot == nil or shot.pools[n] ~= pool then
			if slot ~= nil then
				giveBack(self, shot.pools[n], slot)
			end
			slot = takeOut(self, pool)
			shot.slots[n], shot.pools[n] = slot, pool
		end
		if slot.width ~= item.width or slot.height ~= item.height then
			slot.width, slot.height = item.width, item.height
			backend:setSize(slot.sprite, item.width, item.height)
		end
		if slot.flipX ~= item.flipX or slot.flipY ~= item.flipY then
			slot.flipX, slot.flipY = item.flipX, item.flipY
			backend:setFlip(slot.sprite, item.flipX, item.flipY)
		end
		if slot.color ~= item.color or slot.alpha ~= item.alpha then
			colorSlot(self, slot, item.color, item.alpha)
		end
		local setCut = backend.setCut
		if slot.isCut and setCut ~= nil then
			slot.cutLeft, slot.cutBottom, slot.cutRight, slot.cutTop, slot.isCut = 0, 0, 0, 0, false
			setCut(backend, slot.sprite, 0, 0, 0, 0)
		end
		local at = n * 4 - 4
		places[at + 1], places[at + 2], places[at + 3], places[at + 4] = item.x, item.y, item.rotation, item.level
	end
	for n = #shot.slots, shot.count + 1, -1 do
		giveBack(self, shot.pools[n], shot.slots[n])
		shot.slots[n], shot.pools[n] = nil :: any, nil :: any
	end
end

-- Gives a picture's sprites its new colors. False if it takes more than that.
local function toneShot(self: SpriteFrame, shot: Shot): boolean
	local picture = shot.picture
	local data, count = picture.data, picture.count
	if shot.count ~= count then
		return false
	end
	for at = 0, (count - 1) * STRIDE, STRIDE do
		-- One that flashes may be two sprites, and a quad's color is the first corner's if all have it.
		if readu8(data, at) == picture.QUAD then
			local color = readu32(data, at + 20)
			if
				readu32(data, at + 40) ~= color
				or readu32(data, at + 60) ~= color
				or readu32(data, at + 80) ~= color
				or readu8(data, at + 11) ~= 0
				or readu8(data, at + 23) == 0
			then
				return false
			end
		elseif readu8(data, at) ~= picture.SPRITE or readu8(data, at + 11) ~= 0 or readu8(data, at + 15) == 0 then
			return false
		end
	end
	for n = 1, count do
		local at = (n - 1) * STRIDE
		local quad = readu8(data, at) == picture.QUAD
		local packed, item = readu32(data, if quad then at + 20 else at + 12), shot.items[n]
		local color, alpha = bit32.band(packed, 0xffffff), bit32.rshift(packed, 24) * (255 / 254) / 255
		if quad and alpha > 1 then
			alpha = 1
		end
		if item.color ~= color or item.alpha ~= alpha then
			item.color, item.alpha = color, alpha
			if shot.group ~= nil then
				(self.backend :: any):colorInGroup(shot.group, n, color, alpha)
			else
				colorSlot(self, shot.slots[n], color, alpha)
			end
		end
	end
	shot.tone = picture.tone
	return true
end

-- Shows a picture with its place at x, y, turned by turn, if it is in a box.
local function showShot(
	self: SpriteFrame,
	picture: any,
	x: number,
	y: number,
	turn: number,
	left: number,
	bottom: number,
	right: number,
	top: number
)
	local by = turn - picture.turn
	local cos, sin = 1, 0
	local halfX, halfY = picture.halfX, picture.halfY
	if by ~= 0 then
		local angle = math.rad(by)
		cos, sin = math.cos(angle), math.sin(angle)
		local overX, overY = math.abs(cos), math.abs(sin)
		halfX, halfY = overX * halfX + overY * halfY, overY * halfX + overX * halfY
	end
	local middleX = x + cos * picture.middleX - sin * picture.middleY
	local middleY = y + sin * picture.middleX + cos * picture.middleY
	if
		(middleX + middleY + halfX + halfY) * 0 ~= 0
		or middleX + halfX < left
		or middleX - halfX > right
		or middleY + halfY < bottom
		or middleY - halfY > top
	then
		return
	end
	local shot: Shot = self.shots[picture]
	if self.left <= 0 and (shot == nil or #shot.slots == 0) then
		-- It is filled once, so it comes as a whole, in the next frame or the one after.
		self.pending = true
		return
	end
	if shot == nil then
		shot = {
			picture = picture,
			version = -1,
			tone = -1,
			seen = 0,
			owner = 0,
			items = {},
			count = 0,
			slots = {},
			pools = {},
			group = nil,
			places = {},
			tall = 0,
			x = 0,
			y = 0,
			turn = 0,
			level = 0,
		}
		self.shots[picture] = shot
		table.insert(self.shotOrder, shot)
	end
	shot.seen, shot.owner = self.frame, self.owner
	if shot.version ~= picture.version or (shot.tone ~= picture.tone and not toneShot(self, shot)) then
		fillShot(self, shot)
	end
	if shot.count == 0 then
		return
	end
	local level = levelsFor(self):put(middleX, middleY, halfX, halfY, shot.tall)
	local dx, dy, turned, still = shot.x - x, shot.y - y, math.abs(shot.turn - turn), self.still
	if
		shot.level == level
		and dx <= still
		and dx >= -still
		and dy <= still
		and dy >= -still
		and (turned <= STILL_TURN or turned * (halfX + halfY) * 2 <= self.stillTurn)
	then
		return
	end
	shot.x, shot.y, shot.turn, shot.level = x, y, turn, level
	local places, moves = shot.places, self.moves
	local moved, placements = self.moved, self.placements
	local from, to = 0, moves * 4
	for n, slot in shot.slots do
		local offX, offY = places[from + 1], places[from + 2]
		local atX, atY = x + cos * offX - sin * offY, y + sin * offX + cos * offY
		local rotation, high = (places[from + 3] + by) % 360, level + places[from + 4]
		from += 4
		slot.shown = true
		slot.x, slot.y, slot.level, slot.rotation = atX, atY, high, rotation
		moved[moves + n] = slot.sprite
		placements[to + 1], placements[to + 2], placements[to + 3], placements[to + 4] = atX, atY, high, rotation
		to += 4
	end
	self.moves = moves + #shot.slots
end

-- Shows a file (DrawList.File), all of whose cells are plain sprites: what `run` and `show` do for one, without asking what it could be.
local function showFile(self: SpriteFrame, file: any, left: number, bottom: number, right: number, top: number)
	local regions, xs, ys, turns = file.regions, file.xs, file.ys, file.turns
	local colors, owners = file.colors, file.owners
	local levels, backend, still, stillTurn = self.levels, self.backend, self.still, self.stillTurn
	local put = levels.put
	local moved, placements, ownedSlots, ownedBy = self.moved, self.placements, self.ownedSlots, self.ownedBy
	local moves, owned = self.moves, self.ownedCount
	local wait = if self.later ~= nil then self.later.wait else nil
	for n = 1, file.runs do
		local from, to = file.starts[n], if n < file.runs then file.starts[n + 1] - 1 else file.count
		local width, height, reach = file.widths[n], file.heights[n], file.reaches[n]
		-- Its middle is in there if it is in view.
		local least, most, lowest, highest = left - reach, right + reach, bottom - reach, top + reach
		local first = regions[from]
		local quick: Quick? = self.quick[first.texture]
			or newQuick(self, first.texture, first.u, first.v, first.u2, first.v2)
		-- A sheet has one always.
		local pool = (quick :: Quick).pool
		local slots, used = pool.slots, pool.used
		-- How much of a turn shows.
		local turnStill = math.max(STILL_TURN, stillTurn / (width + height))
		for i = from, to do
			if wait ~= nil and i % WAITS == 0 then
				wait()
			end
			local x, y, packed = xs[i], ys[i], colors[i]
			-- One that is nowhere is in no box.
			if not (x >= least and x <= most and y >= lowest and y <= highest) or packed < 0x1000000 then
				continue
			end
			local color, alpha = 0xffffff, 1
			if packed ~= 0xfeffffff then
				color, alpha = bit32.band(packed, 0xffffff), bit32.rshift(packed, 24) / 254
			end
			local region = regions[i]
			local level, turn = put(levels, x, y, reach, reach), turns[i] % 360
			used += 1
			local slot = slots[used]
			if slot == nil or slot.isCut then
				-- Another sprite.
				local part = self.part
				part[1], part[2], part[3], part[4] = region.u, region.v, region.u2, region.v2
				pool.used = used - 1
				self.moves, self.ownedCount, self.owner = moves, owned, owners[i]
				show(self, pool, x, y, level, turn, width, height, false, false, color, alpha)
				moves, owned, used = self.moves, self.ownedCount, pool.used
				continue
			end
			local owner = owners[i]
			if owner ~= 0 then
				owned += 1
				ownedSlots[owned], ownedBy[owned] = slot, owner
			end
			local dw, dh = slot.width - width, slot.height - height
			if dw > still or dw < -still or dh > still or dh < -still then
				slot.width, slot.height = width, height
				backend:setSize(slot.sprite, width, height)
			end
			if slot.color ~= color or slot.alpha ~= alpha then
				colorSlot(self, slot, color, alpha)
			end
			if slot.cell ~= region then
				slot.cell, slot.part = region, { region.u, region.v, region.u2, region.v2 }
				backend:setPart(slot.sprite, region.u, region.v, region.u2, region.v2)
			end
			local dx, dy, turned = slot.x - x, slot.y - y, slot.rotation - turn
			if
				dx > still
				or dx < -still
				or dy > still
				or dy < -still
				or slot.level ~= level
				or not slot.shown
				or turned > turnStill
				or turned < -turnStill
			then
				slot.shown = true
				slot.x, slot.y, slot.level, slot.rotation = x, y, level, turn
				moves += 1
				moved[moves] = slot.sprite
				local at = moves * 4
				placements[at - 3], placements[at - 2], placements[at - 1], placements[at] = x, y, level, turn
			end
		end
		pool.used = used
	end
	self.moves, self.ownedCount = moves, owned
end

-- Shows a file whose cells are units.
local function showHerd(
	self: SpriteFrame,
	list: any,
	file: any,
	left: number,
	bottom: number,
	right: number,
	top: number,
	pixels: number
)
	if file.count == 0 then
		return
	end
	local herd: any = self.herd or Herd.new(self.backend)
	self.herd = herd
	if herd.shown ~= self.frame then
		herd:begin(self.frame, pixels)
	end
	local waits
	self.left, waits = herd:show(
		file,
		list,
		levelsFor(self):over(if file.flat then 1 else Herd.TALL, file.z),
		left,
		bottom,
		right,
		top,
		self.left,
		if self.later ~= nil then self.later.wait else nil
	)
	self.pending = self.pending or waits
end

-- Shows a list's commands: those in the box, and all steps.
function run(self: SpriteFrame, list: any, left: number, bottom: number, right: number, top: number, pixels: number)
	local levels, box = self.levels, self.box
	local owners: { number }? = if list.owned > 0 then list.owners else nil
	local function outside(x: number, y: number, width: number, height: number): boolean
		-- Turned any way, a box stays within half its diagonal.
		local reach = math.sqrt(width * width + height * height) / 2
		return x + reach < left or x - reach > right or y + reach < bottom or y - reach > top
	end

	local images, whites = self.options.images, self.options.whites
	local SPRITE, QUAD, CALL, PICTURE, CELLS = list.SPRITE, list.QUAD, list.CALL, list.PICTURE, list.CELLS
	local rest = self.options.rest
	local wait = if self.later ~= nil then self.later.wait else nil
	local data, commands, sources, shaders, pixmaps = list.data, list.order, list.sources, list.shaders, list.images
	local looks: { [number]: any }? = if list.looked then list.looks else nil
	local quicks = self.quick
	-- Whether a sprite is shown just where it is drawn, as nearly all of the world's are.
	local plain, changed = false, true
	-- Of the frame's own list.
	local ground = self.ground
	self.ground = nil
	for i = 0, list.count - 1 do
		if rest ~= nil and i % REST == REST - 1 then
			rest()
		end
		if wait ~= nil and i % WAITS == WAITS - 1 then
			wait()
		end
		if i < self.past then
			continue
		end
		local r = commands[i + 1]
		local at = r * STRIDE
		local kind = readu8(data, at)
		if self.pieces > 0 and kind ~= SPRITE and kind ~= QUAD then
			layPieces(self)
		end
		if owners ~= nil then
			self.owner = owners[r + 1]
		end
		if changed and (kind == SPRITE or kind == PICTURE or kind == CELLS) then
			changed = false
			plain = self.mode == "screen" and self.transform == nil and not self.scissored and self.edge == 0
			if plain then
				self.cut[1], self.cut[2], self.cut[3], self.cut[4] = 0, 0, 0, 0
				self.cuts = false
			end
		end
		if kind == SPRITE and plain then
			-- One that says so of itself has nothing more to ask.
			local upright = readu8(data, at + 1) == 1
			local texture = sources[r + 1]
			local quick: Quick? = if texture ~= nil then quicks[texture] else nil
			local u, v, u2, v2 =
				readf32(data, at + 44), readf32(data, at + 48), readf32(data, at + 52), readf32(data, at + 56)
			if quick ~= nil and quick.cells then
				local part = self.part
				part[1], part[2], part[3], part[4] = u, v, u2, v2
			else
				while quick ~= nil and (quick.u ~= u or quick.v ~= v or quick.u2 ~= u2 or quick.v2 ~= v2) do
					quick = quick.next
				end
				if quick == nil and texture ~= nil then
					quick = newQuick(self, texture, u, v, u2, v2)
					if quick ~= nil and quick.cells then
						local part = self.part
						part[1], part[2], part[3], part[4] = u, v, u2, v2
					end
				end
			end
			if
				quick ~= nil
				and not shaders[r + 1]
				and (upright or (not pixmaps[r + 1] and (looks == nil or looks[r + 1] == nil)))
			then
				if self.runLayer ~= nil then
					-- As below.
					levels:over(nil, self.runLayer, true)
					self.runLayer = nil
				end
				local packed = readu32(data, at + 12)
				local alpha = bit32.rshift(packed, 24) * (255 / 254) / 255 * self.fade
				local x, y = readf32(data, at + 16), readf32(data, at + 20)
				local width, height = readf32(data, at + 32), readf32(data, at + 36)
				local tall = if ground ~= nil and quick.image and readf32(data, at + 4) < ground then FINE else nil
				if upright and not quick.grown and alpha > 0 and (x + y + width + height) * 0 == 0 then
					local halfX, halfY = width / 2, height / 2
					x += halfX
					y += halfY
					if
						(x + halfX < left or x - halfX > right or y + halfY < bottom or y - halfY > top)
						and outside(x, y, width, height)
					then
						continue
					end
					local image, color = quick.image, bit32.band(packed, 0xffffff)
					if quick.pool == self.rects and mayWait(self, halfX, halfY) then
						piece(self, x, y, halfX, halfY, x, y, 0, width, height, color, alpha, 0)
						continue
					elseif self.pieces > 0 then
						layPieces(self)
					end
					local level = levels:put(x, y, halfX, halfY, tall)
					show(
						self,
						quick.pool,
						x,
						y,
						level,
						0,
						width,
						height,
						image and quick.backX,
						image and quick.backY,
						color,
						alpha
					)
					continue
				end
				local rotation = readf32(data, at + 40)
				if width == 0 or height == 0 or alpha <= 0 or (x + y + width + height + rotation) * 0 ~= 0 then
					continue
				end
				local halfX, halfY = width / 2, height / 2
				local cos, sin = 1, 0
				if rotation % 90 == 0 and rotation ~= 0 then
					-- By quarters, as what lies on tiles is.
					local quarter = rotation / 90 % 4
					rotation = quarter * 90
					if quarter % 2 == 0 then
						cos = 1 - quarter
					else
						cos, sin = 0, 2 - quarter
					end
					local offX, offY = readf32(data, at + 24), readf32(data, at + 28)
					local dx, dy = halfX - offX, halfY - offY
					x += offX + cos * dx - sin * dy
					y += offY + sin * dx + cos * dy
				elseif rotation > 1e-6 or rotation < -1e-6 then
					local angle = math.rad(rotation)
					cos, sin = math.cos(angle), math.sin(angle)
					local offX, offY = readf32(data, at + 24), readf32(data, at + 28)
					local dx, dy = halfX - offX, halfY - offY
					x += offX + cos * dx - sin * dy
					y += offY + sin * dx + cos * dy
					rotation %= 360
				else
					x += halfX
					y += halfY
					rotation = 0
				end
				local flipX, flipY = quick.backX, quick.backY
				if width < 0 then
					width, halfX, flipX = -width, -halfX, not flipX
				end
				if height < 0 then
					height, halfY, flipY = -height, -halfY, not flipY
				end
				-- Of the box it is within.
				if rotation ~= 0 then
					local overX, overY = if cos < 0 then -cos else cos, if sin < 0 then -sin else sin
					halfX, halfY = overX * halfX + overY * halfY, overY * halfX + overX * halfY
				end
				if
					(x + halfX < left or x - halfX > right or y + halfY < bottom or y - halfY > top)
					and outside(x, y, width, height)
				then
					continue
				end
				local mixed = readu8(data, at + 11)
				if mixed == 0 and quick.pool == self.rects and mayWait(self, halfX, halfY) then
					local color = bit32.band(packed, 0xffffff)
					piece(self, x, y, halfX, halfY, x, y, rotation, width, height, color, alpha, 0)
					continue
				elseif self.pieces > 0 then
					layPieces(self)
				end
				local level = levels:put(x, y, halfX, halfY, tall)
				local middleX, middleY, wide, high = x, y, width, height
				if quick.grown then
					local moveX = quick.moveX * (if flipX then -width else width)
					local moveY = quick.moveY * (if flipY then -height else height)
					x += moveX * cos - moveY * sin
					y += moveX * sin + moveY * cos
					width *= quick.growX
					height *= quick.growY
				elseif not quick.image then
					flipX, flipY = false, false
				end
				local color = bit32.band(packed, 0xffffff)
				if mixed == 0 then
					show(self, quick.pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
					continue
				end
				-- One that flashes, as below.
				local mix = readu32(data, at + 8)
				local white, near = nil, false
				if quick.image and whites ~= nil then
					white, near = whiteOf(whites, texture, quick.shown, color, mix)
				end
				if near then
					show(self, quick.pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
					continue
				end
				if white == nil then
					color = tint(list, packed, mix)
					show(self, quick.pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
					continue
				end
				if mixed < MIXED then
					show(self, quick.pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
					level = levels:put(middleX, middleY, halfX, halfY, tall)
				end
				color = tint(list, packed, bit32.bor(mix, 0xff000000))
				alpha *= math.min(1, mixed / MIXED)
				local pool = objectPool(self, white, 0, 0, 1, 1)
				show(self, pool, middleX, middleY, level, rotation, wide, high, flipX, flipY, color, alpha)
				continue
			end
		end
		if kind == PICTURE then
			if plain and self.fade == 1 then
				if self.runLayer ~= nil then
					levels:over(nil, self.runLayer, true)
					self.runLayer = nil
				end
				local x, y, turn = readf32(data, at + 16), readf32(data, at + 20), readf32(data, at + 40)
				showShot(self, sources[r + 1], x, y, turn, left, bottom, right, top)
			else
				-- Into a buffer, cut or turned: one by one.
				local past = self.past
				self.past = 0
				run(self, list:unfold(i), left, bottom, right, top, pixels)
				self.past = past
			end
			continue
		end
		if kind == CELLS then
			if plain and self.fade == 1 then
				if self.runLayer ~= nil then
					levels:over(nil, self.runLayer, true)
					self.runLayer = nil
				end
				local file = sources[r + 1]
				if file.whole and self.standing == nil then
					showHerd(self, list, file, left, bottom, right, top, pixels)
				else
					showFile(self, file, left, bottom, right, top)
				end
			else
				local past = self.past
				self.past = 0
				run(self, list:unfile(i), left, bottom, right, top, pixels)
				self.past = past
			end
			continue
		end
		if kind == CALL and target(self, list, i, pixels) then
			changed = true
			continue
		elseif self.mode ~= "screen" then
			if self.mode == "draw" then
				(images :: Images):draw(list, i)
			elseif self.mode == "background" and kind == CALL then
				(self.options.background :: Background):step(list:source(i))
			elseif self.mode == "mask" and (kind == SPRITE or kind == QUAD) then
				cover(self, list, i)
			end
			-- A projection and a transform last after the buffer's end.
			if kind == list.PROJECTION or kind == list.TRANSFORM or (self.mode == "mask" and kind == list.STENCIL) then
				step(self, list, i, box[1], box[2], box[3], box[4], pixels)
				changed = true
			end
			continue
		end
		if (kind == SPRITE or kind == QUAD) and self.runLayer ~= nil then
			-- Whatever comes after kept lists is over them, and the next ones over it.
			levels:over(nil, self.runLayer, true)
			self.runLayer = nil
		end
		if kind == SPRITE then
			local x, y, width, height, rotation = list:rect(i)
			if self.transform ~= nil then
				x, y, width, height, rotation = transformed(self.transform, x, y, width, height, rotation)
			end
			if
				not finite(x, y, width, height, rotation)
				or width == 0
				or height == 0
				or outside(x, y, width, height)
			then
				continue
			end
			local color, alpha = tint(list, list:color(i), list:mixColor(i))
			alpha *= self.fade
			if alpha <= 0 then
				continue
			end
			-- A region that runs backwards over its texture is a flipped one.
			local u, v, u2, v2 = list:uv(i)
			local texture = list:source(i)
			local flipX, flipY = (width < 0) ~= (u2 < u), (height < 0) ~= (v2 < v)
			rotation %= 360
			if images ~= nil and texture ~= nil and (texture.name == "framebuffer" or list:image(i) ~= nil) then
				self:object(images, list, i, x, y, width, height, rotation, flipX, flipY, color, alpha)
				continue
			end
			if list.looked then
				texture = dressed(self, list:look(i), texture)
			end
			if texture ~= nil and repeated(texture, u, v, u2, v2) then
				width, height = math.abs(width), math.abs(height)
				tiled(self, texture, nil, u, v, u2, v2, x, y, width, height, rotation, flipX, flipY, color, alpha)
				continue
			end
			local shown = shownOf(self, texture, u, v, u2, v2)
			local pool = shown.pool
			if pool == nil then
				continue
			end
			if pool.look.cells then
				local part = self.part
				part[1], part[2], part[3], part[4] = u, v, u2, v2
			end
			if self.edge > 0 and pool.look.kind == "rect" then
				local cos, sin = math.cos(math.rad(rotation)) / 2, math.sin(math.rad(rotation)) / 2
				local ax, ay, bx, by = width * cos, width * sin, -height * sin, height * cos
				self.shields:add(
					x - ax - bx,
					y - ay - by,
					x - ax + bx,
					y - ay + by,
					x + ax + bx,
					y + ay + by,
					x + ax - bx,
					y + ay - by,
					color
				)
				continue
			end
			local shader = if whites ~= nil then list:shader(i) else nil
			if
				shader ~= nil
				and pool.look.kind == "image"
				and self:shaded(shader, shown, texture, x, y, width, height, rotation, flipX, flipY, color, alpha)
			then
				continue
			end
			if whites ~= nil and pool.look.kind == "image" and bit32.rshift(list:mixColor(i), 24) > 0 then
				local mix = list:mixColor(i)
				local white, near = whiteOf(whites, texture, shown, list:color(i), mix)
				if near then
					color = tint(list, list:color(i), 0)
				elseif white ~= nil then
					local mixed, own = bit32.rshift(mix, 24), tint(list, list:color(i), 0)
					if mixed < MIXED then
						self:image(shown, texture, x, y, width, height, rotation, flipX, flipY, own, alpha)
					end
					color, alpha =
						tint(list, list:color(i), bit32.bor(mix, 0xff000000)), alpha * math.min(1, mixed / MIXED)
					self:over(white, x, y, width, height, rotation, flipX, flipY, color, alpha, shown.sliding)
					continue
				end
			end
			self:image(shown, texture, x, y, width, height, rotation, flipX, flipY, color, alpha)
		elseif kind == QUAD then
			local discs = self.options.discs
			-- One of a single color is none.
			local count = if discs ~= nil and readu32(data, at + 20) ~= readu32(data, at + 40)
				then discAt(list, i)
				else 0
			local letters = if count == 0 and self.lines then written(self, list, i, outside) else 0
			if letters > 0 then
				self.past = i + letters
			elseif count == 0 and self.slices and sliced(self, list, i, outside) then
				self.past = i + 9
			elseif count == 0 or not disc(self, discs :: Discs, list, i, count) then
				self:quad(list, i, outside)
			end
		else
			step(self, list, i, box[1], box[2], box[3], box[4], pixels)
			changed = true
		end
	end
	if self.pieces > 0 then
		layPieces(self)
	end
end

function SpriteFrame.draw(
	self: SpriteFrame,
	list: any,
	left: number,
	bottom: number,
	right: number,
	top: number,
	pixels: number,
	base: number,
	transform: { number }?,
	clip: { number }?
)
	local levels = self.outerLevels
	-- A frame that failed may have left them otherwise.
	self.levels, self.into = levels, nil
	self.outer, self.inner, self.transform, self.scissored = transform, nil, transform, clip ~= nil
	if clip ~= nil then
		table.move(clip, 1, 4, 1, self.clip)
	end
	self.runLayer = nil
	self.mode, self.fade, self.edge, self.past = "screen", 1, 0, 0
	self.slices = SpriteFrame.SLICES and self.backend.slices == true
	self.lines = SpriteFrame.LINES and self.backend.setText ~= nil
	table.clear(self.modes)
	self.masked, self.before = false, nil
	local port = self.viewport
	port[1], port[2], port[3], port[4] = left, bottom, right - left, top - bottom
	local box, beside = self.box, self.beside
	box[1], box[2], box[3], box[4] = left, bottom, right, top
	levels:within(left - beside, bottom - beside, right + beside, top + beside)
	levels:clear(base)
	self.moves = 0
	self.owner, self.ownedCount = 0, 0
	for _, pool in self.order do
		pool.last = pool.used
		pool.used = 0
		pool.sorted = false
		if pool.places ~= nil then
			pool.unasked += 1
			if pool.unasked > ASKED then
				forgetPlaces(pool)
			end
		end
	end
	self.waits, self.near = 0, self.options.near
	self.pieces, self.runCount = 0, 0
	self.ground = self.options.ground
	run(self, list, left - beside, bottom - beside, right + beside, top + beside, pixels)
	if self.waits > 0 then
		settle(self)
	end
	local later = self.later
	if later ~= nil then
		-- From here on it is laid down.
		later.wait("the picture")
		self.later = nil
		later:lay()
	end

	-- What the last frame showed and this one doesn't.
	dropShots(self)
	local backend, gone = self.backend, false
	local made, spare = self.made, backend.spare or backend.destroy
	for _, pool in self.order do
		hideFrom(self, pool, pool.used + 1, pool.last)
		if pool.used == 0 and pool.look.text ~= nil and not pool.waits then
			pool.waits = true
			table.insert(self.unread[pool.look.page], pool)
		end
		if #pool.slots > pool.used then
			pool.idle += 1
			if pool.idle > self.keep then
				pool.idle = 0
				-- They may be among them.
				hideFound(backend)
				for n = #pool.slots, pool.used + 1, -1 do
					unfile(pool.slots[n])
					spare(backend, pool.slots[n].sprite)
					pool.slots[n] = nil
					self.made -= 1
				end
				gone = gone or pool.used == 0 and pool.out == 0 and pool.object ~= nil
			end
		else
			pool.idle = 0
		end
	end
	if gone then
		-- An image made as the game runs doesn't come back once another took its place.
		for n = #self.order, 1, -1 do
			local pool = self.order[n]
			if pool.object ~= nil and #pool.slots == 0 and pool.out == 0 then
				table.remove(self.order, n)
				self.pools[pool.object] = nil
				self.pages[pool.look.object] = nil
			end
		end
	end

	if later ~= nil then
		arrive(self, list, later)
	elseif self.moves > 0 then
		-- What goes away does so in the same call.
		backend:move(self.moved, self.placements, self.moves, hidden, hides)
		if hides > 0 then
			table.clear(hidden)
			hides = 0
		end
	else
		hideFound(backend)
	end
	if self.herd ~= nil then
		self.herd:finish(self.frame)
	end
	if self.made < made then
		-- A frame that moved more than this one left its sprites there, and those that went are among them.
		table.clear(self.moved)
		self.spareOld = nil
	end
end

-- A sprite of an image made as the game runs.
function SpriteFrame.object(
	self: SpriteFrame,
	images: Images,
	list: any,
	i: number,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number
)
	local background = self.options.background
	local behind = if background ~= nil then background:find(list:source(i)) else nil
	if behind ~= nil then
		local pool = poolOf(self, "\0background", "rect", nil, 0, 0, 1, 1)
		pool.look.scene = behind
		local cut = self.cut
		cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
		show(self, pool, x, y, levelsFor(self):over(), 0, math.abs(width), math.abs(height), false, false, 0xffffff, 1)
		return
	end
	local object, map, black = images:find(list:source(i), list:image(i))
	if object == nil then
		return
	end
	local u, v, u2, v2 = list:uv(i)
	if repeated(list:source(i), u, v, u2, v2) and not map then
		width, height = math.abs(width), math.abs(height)
		tiled(self, nil, object, u, v, u2, v2, x, y, width, height, rotation, flipX, flipY, color, alpha)
		return
	end
	local minU, minV, maxU, maxV = math.min(u, u2), math.min(v, v2), math.max(u, u2), math.max(v, v2)
	if list:source(i).name == "framebuffer" then
		-- A buffer's texture coordinates go up, from its bottom.
		minV, maxV = 1 - maxV, 1 - minV
		flipY = not flipY
	end
	width, height = math.abs(width), math.abs(height)
	local box = self.box
	if
		map
		and self.parted
		and self.backend.setLook ~= nil
		and self.transform == nil
		and maxU > minU
		and maxV > minV
		and (
			math.max(x - width / 2, box[1]) > box[1] + CUTS
			or math.min(x + width / 2, box[3]) < box[3] - CUTS
			or math.max(y - height / 2, box[2]) > box[2] + CUTS
			or math.min(y + height / 2, box[4]) < box[4] - CUTS
		)
	then
		-- Less than all that is seen of it was asked for (Camera.detail), and no more is to be there.
		if clipped(self, "image", x, y, width, height, rotation) then
			local part = self.part
			part[1], part[2], part[3], part[4] = minU, minV, maxU, maxV
			local pool = objectPool(self, object, 0, 0, 1, 1, nil, true)
			local level = levelsFor(self):over()
			show(
				self,
				pool,
				x,
				y,
				level,
				rotation,
				width,
				height,
				flipX,
				flipY,
				if black then 0 else color,
				if black then 1 else alpha
			)
		end
		return
	end
	if map and maxU > minU and maxV > minV then
		-- All of it, which stays where it is as the camera moves.
		local growX, growY = 1 / (maxU - minU), 1 / (maxV - minV)
		x += (0.5 - (minU + maxU) / 2) * growX * width * (if flipX then -1 else 1)
		y += ((minV + maxV) / 2 - 0.5) * growY * height * (if flipY then -1 else 1)
		width, height = width * growX, height * growY
		if black then
			color, alpha = 0, 1
		end
		if clipped(self, "image", x, y, width, height, rotation) then
			local pool = objectPool(self, object, 0, 0, 1, 1)
			show(self, pool, x, y, levelsFor(self):over(), rotation, width, height, flipX, flipY, color, alpha)
		end
		return
	end
	local pool = objectPool(self, object, minU, minV, maxU, maxV)
	local some: boolean
	some, x, y, width, height = clipped(self, "image", x, y, width, height, rotation)
	if some then
		local level = levelsFor(self):place(x, y, width, height, rotation)
		show(self, pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
	end
end

-- The color some of the way from one to another.
local function between(from: number, to: number, way: number): number
	local color = 0
	for shift = 0, 16, 8 do
		local a, b = bit32.extract(from, shift, 8), bit32.extract(to, shift, 8)
		color = bit32.bor(color, bit32.lshift(math.round(a + (b - a) * way), shift))
	end
	return color
end

-- Whether two colors, alpha and all, are so far apart that one between them would be seen to be another.
local function apart(a: number, b: number): boolean
	for shift = 0, 24, 8 do
		if math.abs(bit32.extract(a, shift, 8) - bit32.extract(b, shift, 8)) > RUNS then
			return true
		end
	end
	return false
end

-- Shows a rectangle whose color goes evenly from its first two corners' to its last two's. False if it isn't one.
local function ramp(
	self: SpriteFrame,
	list: any,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	from: number,
	to: number,
	mix: number
): boolean
	local x, y, width, height, turned = Shapes.box(x1, y1, x2, y2, x3, y3, x4, y4)
	if x == nil then
		return false
	end
	local rotation = turned % 360
	local left, newX, newY, newWidth, newHeight = clipped(self, "rect", x, y, width, height, rotation)
	if not left then
		return true
	end
	local color, alpha = tint(list, from, mix)
	local color2, alpha2 = tint(list, to, mix)
	if newWidth < width then
		-- A scissor leaves only some of the way.
		local angle = math.rad(rotation)
		local middle = ((newX - x) * math.cos(angle) + (newY - y) * math.sin(angle)) / width + 0.5
		local half = newWidth / width / 2
		local first, last = color, alpha
		color, alpha = between(first, color2, middle - half), last + (alpha2 - last) * (middle - half)
		color2, alpha2 = between(first, color2, middle + half), last + (alpha2 - last) * (middle + half)
	end
	if alpha <= 0 and alpha2 <= 0 then
		return true
	end
	local pool = poolOf(self, "\0run", "rect", nil, 0, 0, 1, 1)
	pool.look.runs = true
	local part = self.part
	part[1], part[2], part[3], part[4] = color2, alpha2 * self.fade, 0, 0
	local level = levelsFor(self):place(newX, newY, newWidth, newHeight, rotation)
	show(self, pool, newX, newY, level, rotation, newWidth, newHeight, false, false, color, alpha * self.fade)
	return true
end

-- By what share the two sides of something may be of another scale.
local EVEN = 1 / 100

-- Whether the letters of a text are one sprite where the host sets them as the game does (written), for a comparison.
SpriteFrame.LINES = true
-- How far from where the game has it the middle of each letter may be then, in pixels. The game rounds how wide each is, and Roblox moves some closer to
-- the one before.
local OFF = 1
-- How far a letter's box may be from the one before, in the list's units: they are rounded up, and the next one's place isn't.
local BESIDE = 2
-- The most letters of one text, and how many texts are remembered: a clock never ends.
local LONGEST, TEXTS = 200, 4000

-- Whether a character stands in a text as it does alone. Marks go on the letter before, some scripts join their letters or run to the left, and an icon is no
-- letter.
local function stands(code: number): boolean
	return code >= 0x20 and code < 0x300
		or code >= 0x370 and code < 0x483
		or code >= 0x48A and code < 0x590
		or code >= 0x1E00 and code < 0x2000
		or code >= 0x2010 and code < 0x2028
		or code >= 0x2030 and code < 0x205F
		or code >= 0x2070 and code < 0x20D0
		or code >= 0x2100 and code < 0x2C00
		or code >= 0x3000 and code < 0x302A
		or code >= 0x3030 and code < 0x3099
		or code >= 0x309B and code < 0xA000
		or code >= 0xAC00 and code < 0xD7A4
		or code >= 0xFF01 and code < 0xFFA0
end

-- The pool of a text. One that isn't shown gets this text if there is one, so that a clock doesn't leave a sprite behind for each second.
local function linePool(self: SpriteFrame, page: any, line: Line, text: string): Pool
	local pool = line.pool
	if pool ~= nil and pool.look.text == text then
		return pool
	end
	local number = self.pages[page]
	if number == nil then
		number = self.pageCount + 1
		self.pageCount = number
		self.pages[page] = number
	end
	local key = `\0line{number}\0{text}`
	pool = self.pools[key]
	if pool == nil then
		local unread = self.unread[page]
		if unread == nil then
			unread = {}
			self.unread[page] = unread
		end
		local free: Pool? = nil
		while free == nil and #unread > 0 do
			local other = table.remove(unread, 1) :: Pool
			other.waits = false
			if other.used == 0 and other.last == 0 then
				free = other
			end
		end
		if free ~= nil then
			self.pools[`\0line{number}\0{free.look.text}`] = nil
			self.pools[key] = free
			free.look.text, free.idle = text, 0
			for _, slot in free.slots do
				(self.backend.setText :: any)(self.backend, slot.sprite, text)
			end
			pool = free
		else
			local made = poolOf(self, key, "glyph", nil, 0, 0, 1, 1)
			made.look.text, made.look.font, made.look.page = text, page.font, page
			pool = made
		end
	end
	line.pool = pool
	return pool :: Pool
end

-- Shows the letters of a text (written) from one to another, by their numbers: as one sprite if the host sets each where the game does, or as two halves, each
-- by itself, and so on.
local function lay(
	self: SpriteFrame,
	list: any,
	i: number,
	from: number,
	to: number,
	outside: (number, number, number, number) -> boolean
)
	local codes = self.codes
	while from <= to and codes[from] == SPACE do
		from += 1
	end
	while from <= to and codes[to] == SPACE do
		to -= 1
	end
	if from >= to then
		if from == to then
			self:quad(list, i + from - 1, outside)
		end
		return
	end
	local data, first = list.data, list.order[i + from]
	local at = first * STRIDE
	local page = list.sources[first + 1]
	local left, right = self.starts[from], self.ends[to]
	local bottom, top = readf32(data, at + 16), readf32(data, at + 36)
	local m = self.transform
	if m ~= nil then
		left, right, bottom, top = m[1] * left + m[7], m[1] * right + m[7], m[5] * bottom + m[8], m[5] * top + m[8]
	end
	local width, height = right - left, top - bottom
	if (left + right + bottom + top) * 0 ~= 0 then
		return
	end
	local x, y = left + width / 2, bottom + height / 2
	if outside(x, y, width, height) then
		return
	end

	local texts = self.texts[page]
	if texts == nil or self.textCount > TEXTS then
		if texts ~= nil then
			table.clear(self.texts)
			self.textCount = 0
		end
		texts = {}
		self.texts[page] = texts
	end
	local text, font = utf8.char(table.unpack(codes, from, to)), page.font
	local line = texts[text]
	if line == nil then
		local em, middles = font.face.middles(codes, from, to)
		line = { em = em, middles = middles, pool = nil, width = -1, height = -1, fits = false }
		texts[text] = line
		self.textCount += 1
	end
	if line.width ~= width or line.height ~= height then
		line.width, line.height, line.fits = width, height, true
		local size, starts, ends = font.parameter.size, self.starts, self.ends
		local scale, across = size * height / font.face.boxHeight(size), width / (ends[to] - starts[from])
		-- The host has it in the middle of its box.
		local begins = (width - line.em * scale) / 2
		for n = from, to do
			local wanted = ((starts[n] + ends[n]) / 2 - starts[from]) * across
			if codes[n] ~= SPACE and math.abs(begins + line.middles[n - from + 1] * scale - wanted) > OFF then
				line.fits = false
				break
			end
		end
	end
	if not line.fits then
		-- At the space that is nearest the middle, if there is one.
		local middle = (from + to) // 2
		local cut = middle
		for away = 0, middle - from do
			if codes[middle - away] == SPACE then
				cut = middle - away
				break
			elseif codes[middle + away] == SPACE then
				cut = middle + away
				break
			end
		end
		lay(self, list, i, from, cut, outside)
		lay(self, list, i, cut + 1, to, outside)
		return
	end

	local mix, given = readu32(data, at + 8), readu32(data, at + 20)
	local color, alpha = bit32.band(given, 0xffffff), bit32.rshift(given, 24) * (255 / 254) / 255
	if bit32.rshift(mix, 24) ~= 0 then
		color, alpha = tint(list, given, mix)
	end
	alpha = math.min(1, alpha) * self.fade
	if alpha <= 0 then
		return
	end
	local shown, newX, newY, newWidth, newHeight = clipped(self, "glyph", x, y, width, height, 0)
	if shown then
		local pool = linePool(self, page, line, text)
		local level = levelsFor(self):place(newX, newY, newWidth, newHeight, 0)
		show(self, pool, newX, newY, level, 0, newWidth, newHeight, false, false, color, alpha)
	end
end

-- Shows a text whose first letter is the ith command, with as few sprites as look the same. Gives how many letters it has: 0 if it isn't one, or a single
-- letter. They are of one color, and stand side by side. What has a border is wider than its letters are (Fonts), so those stay single.
function written(self: SpriteFrame, list: any, i: number, outside: (number, number, number, number) -> boolean): number
	local data, order, sources = list.data, list.order, list.sources
	local first = order[i + 1]
	local page = sources[first + 1]
	local font = if type(page) == "table" then rawget(page, "font") else nil
	if
		font == nil
		or font.face.middles == nil
		or font.parameter.borderWidth > 0
		or font.parameter.spaceX ~= 0
		or self.find == nil
		or self.into ~= nil
		or self.standing ~= nil
		or self.edge > 0
		or list.looked
	then
		return 0
	end
	local m = self.transform
	if m ~= nil and (m[2] ~= 0 or m[4] ~= 0 or m[1] <= 0 or math.abs(m[1] - m[5]) > m[1] * EVEN) then
		return 0
	end
	local at = first * STRIDE
	local mix, color, bottom, top =
		readu32(data, at + 8), readu32(data, at + 20), readf32(data, at + 16), readf32(data, at + 36)
	local find, codes, starts, ends = self.find :: Find, self.codes, self.starts, self.ends
	local count = 0
	for n = 0, math.min(LONGEST, list.count - i) - 1 do
		local r = order[i + n + 1]
		local one = r * STRIDE
		if readu8(data, one) ~= list.QUAD or sources[r + 1] ~= page or readu32(data, one + 8) ~= mix then
			break
		end
		local x1, x2 = readf32(data, one + 12), readf32(data, one + 52)
		if
			x2 <= x1
			or readf32(data, one + 32) ~= x1
			or readf32(data, one + 72) ~= x2
			or readf32(data, one + 16) ~= bottom
			or readf32(data, one + 76) ~= bottom
			or readf32(data, one + 36) ~= top
			or readf32(data, one + 56) ~= top
			or readu32(data, one + 20) ~= color
			or readu32(data, one + 40) ~= color
			or readu32(data, one + 60) ~= color
			or readu32(data, one + 80) ~= color
			or n > 0 and math.abs(x1 - ends[n]) > BESIDE
		then
			break
		end
		local code = find(
			page,
			readf32(data, one + 24),
			readf32(data, one + 28),
			readf32(data, one + 64),
			readf32(data, one + 68)
		)
		if code == nil or not stands(code) then
			break
		end
		count = n + 1
		codes[count], starts[count], ends[count] = code, x1, x2
	end
	if count < 2 or top <= bottom then
		return 0
	end
	lay(self, list, i, 1, count, outside)
	return count
end

-- Whether what nine quads of a nine patch show is one sprite (sliced), for a comparison.
SpriteFrame.SLICES = true
-- How far the edges of its pieces may be from each other, in the list's units.
local MEETS = 1 / 64

-- Shows the nine quads of a nine patch (NinePatch.draw), from the ith command on, as one sprite: false if they aren't, or one can't show them, as at a
-- scissor's edge or where it is smaller than its corners. They come row by row from the bottom left.
function sliced(self: SpriteFrame, list: any, i: number, outside: (number, number, number, number) -> boolean): boolean
	if i + 8 >= list.count or self.into ~= nil or self.standing ~= nil or self.edge > 0 or list.looked then
		return false
	end
	local data, order, sources = list.data, list.order, list.sources
	local first = order[i + 1]
	local texture = sources[first + 1]
	if texture == nil or sources[order[i + 9] + 1] ~= texture or texture.object ~= nil then
		return false
	end
	local at, last = first * STRIDE, order[i + 9] * STRIDE
	-- Characters are quads too: the second of those doesn't begin where the first ends.
	if readf32(data, order[i + 2] * STRIDE + 12) ~= readf32(data, at + 52) then
		return false
	end
	local left, bottom, u, v =
		readf32(data, at + 12), readf32(data, at + 16), readf32(data, at + 24), readf32(data, at + 28)
	local innerLeft, innerBottom = readf32(data, at + 52), readf32(data, at + 56)
	local innerU, innerV = readf32(data, at + 64), readf32(data, at + 68)
	local innerRight, innerTop = readf32(data, last + 12), readf32(data, last + 16)
	local innerU2, innerV2 = readf32(data, last + 24), readf32(data, last + 28)
	local right, top, u2, v2 =
		readf32(data, last + 52), readf32(data, last + 56), readf32(data, last + 64), readf32(data, last + 68)
	if
		not (left < innerLeft and innerLeft < innerRight and innerRight < right)
		or not (bottom < innerBottom and innerBottom < innerTop and innerTop < top)
		or not (u < innerU and innerU < innerU2 and innerU2 < u2 and v > innerV and innerV > innerV2 and innerV2 > v2)
	then
		return false
	end
	local wide, high = texture.width, texture.height
	-- How large a pixel of the image is on each side.
	local scale = (innerLeft - left) / ((innerU - u) * wide)
	for _, other in
		{
			(right - innerRight) / ((u2 - innerU2) * wide),
			(innerBottom - bottom) / ((v - innerV) * high),
			(top - innerTop) / ((innerV2 - v2) * high),
		}
	do
		if math.abs(other - scale) > scale * EVEN then
			return false
		end
	end
	local color = readu32(data, at + 20)
	local texelU, texelV = 1 / wide, 1 / high
	for n = 0, 8 do
		local r = order[i + n + 1]
		local one = r * STRIDE
		if
			readu8(data, one) ~= list.QUAD
			or sources[r + 1] ~= texture
			or readu32(data, one + 8) ~= readu32(data, at + 8)
		then
			return false
		end
		local column, row = n % 3, n // 3
		local x1 = if column == 0 then left elseif column == 1 then innerLeft else innerRight
		local x2 = if column == 0 then innerLeft elseif column == 1 then innerRight else right
		local y1 = if row == 0 then bottom elseif row == 1 then innerBottom else innerTop
		local y2 = if row == 0 then innerBottom elseif row == 1 then innerTop else top
		local s1 = if column == 0 then u elseif column == 1 then innerU else innerU2
		local s2 = if column == 0 then innerU elseif column == 1 then innerU2 else u2
		local t1 = if row == 0 then v elseif row == 1 then innerV else innerV2
		local t2 = if row == 0 then innerV elseif row == 1 then innerV2 else v2
		for corner = 0, 3 do
			local from = one + 12 + corner * 20
			local x, y = if corner < 2 then x1 else x2, if corner == 0 or corner == 3 then y1 else y2
			local s, t = if corner < 2 then s1 else s2, if corner == 0 or corner == 3 then t1 else t2
			if
				math.abs(readf32(data, from) - x) > MEETS
				or math.abs(readf32(data, from + 4) - y) > MEETS
				or readu32(data, from + 8) ~= color
				or math.abs(readf32(data, from + 12) - s) > texelU
				or math.abs(readf32(data, from + 16) - t) > texelV
			then
				return false
			end
		end
	end

	local m = self.transform
	if m ~= nil then
		if m[2] ~= 0 or m[4] ~= 0 or m[1] <= 0 or math.abs(m[1] - m[5]) > m[1] * EVEN then
			return false
		end
		left, right, bottom, top = m[1] * left + m[7], m[1] * right + m[7], m[5] * bottom + m[8], m[5] * top + m[8]
		scale *= m[1]
	end
	local width, height = right - left, top - bottom
	if (width + height) * 0 ~= 0 then
		return false
	end
	-- Roblox makes corners that don't fit smaller, and upstream has them over each other.
	local rest, rest2 = 1 - (innerU2 - innerU) / (u2 - u), 1 - (innerV - innerV2) / (v - v2)
	if width < rest * (u2 - u) * wide * scale or height < rest2 * (v - v2) * high * scale then
		return false
	end
	local x, y = left + width / 2, bottom + height / 2
	if outside(x, y, width, height) then
		return true
	end
	if self.scissored then
		local clip = self.clip
		if right <= clip[1] or left >= clip[3] or top <= clip[2] or bottom >= clip[4] then
			return true
		elseif left < clip[1] or right > clip[3] or bottom < clip[2] or top > clip[4] then
			return false
		end
	end

	local pool = self.slicePools[texture]
	if pool == nil then
		if repeated(texture, u, v2, u2, v) or shownOf(self, texture, u, v2, u2, v).grown then
			return false
		end
		-- An icon on a font's page is another image's.
		if self.find ~= nil then
			local code, region = self.find(texture, u, v2, u2, v)
			if code ~= nil or region ~= nil then
				return false
			end
		end
		local name = nameOf(texture)
		pool = poolOf(self, `{name}\0slice`, "image", name, u, v2, u2, v)
		local look = pool.look
		look.cells = true
		look.slice = { innerU - u, innerV2 - v2, u2 - innerU2, v - innerV }
		self.slicePools[texture] = pool
	end
	if pool.look.u ~= u or pool.look.v ~= v2 or pool.look.u2 ~= u2 or pool.look.v2 ~= v then
		return false
	end
	local mix, tinted, alpha =
		readu32(data, at + 8), bit32.band(color, 0xffffff), bit32.rshift(color, 24) * (255 / 254) / 255
	if bit32.rshift(mix, 24) ~= 0 then
		tinted, alpha = tint(list, color, mix)
	end
	alpha = math.min(1, alpha) * self.fade
	if alpha <= 0 then
		return true
	end
	local cut, part = self.cut, self.part
	cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
	part[1], part[2], part[3], part[4] = scale * wide, 0, 0, 0
	local level = levelsFor(self):put(x, y, width / 2, height / 2)
	show(self, pool, x, y, level, 0, width, height, false, false, tinted, alpha)
	return true
end

function SpriteFrame.quad(self: SpriteFrame, list: any, i: number, outside: (number, number, number, number) -> boolean)
	local data, r = list.data, list.order[i + 1]
	local at = r * STRIDE
	local mix = readu32(data, at + 8)
	local x1, y1, c1 = readf32(data, at + 12), readf32(data, at + 16), readu32(data, at + 20)
	local x2, y2, c2 = readf32(data, at + 32), readf32(data, at + 36), readu32(data, at + 40)
	local x3, y3, c3 = readf32(data, at + 52), readf32(data, at + 56), readu32(data, at + 60)
	local x4, y4, c4 = readf32(data, at + 72), readf32(data, at + 76), readu32(data, at + 80)
	local u1, v1, u3, v3 =
		readf32(data, at + 24), readf32(data, at + 28), readf32(data, at + 64), readf32(data, at + 68)
	-- Not turned, as nearly all are: letters, icons and boxes. Its corners say all that box would.
	local upright = x1 == x2 and x3 == x4 and y1 == y4 and y2 == y3 and x3 - x1 > UPRIGHT and y2 - y1 > UPRIGHT
	if not upright and dot(self, list, i, outside) then
		return
	end
	local m = self.transform
	if m ~= nil then
		x1, y1 = m[1] * x1 + m[4] * y1 + m[7], m[2] * x1 + m[5] * y1 + m[8]
		x2, y2 = m[1] * x2 + m[4] * y2 + m[7], m[2] * x2 + m[5] * y2 + m[8]
		x3, y3 = m[1] * x3 + m[4] * y3 + m[7], m[2] * x3 + m[5] * y3 + m[8]
		x4, y4 = m[1] * x4 + m[4] * y4 + m[7], m[2] * x4 + m[5] * y4 + m[8]
		upright = false
	end
	if (x1 + x2 + x3 + x4 + y1 + y2 + y3 + y4) * 0 ~= 0 then
		return
	end
	local minX, maxX, minY, maxY = x1, x3, y1, y2
	if not upright then
		minX, maxX = math.min(x1, x2, x3, x4), math.max(x1, x2, x3, x4)
		minY, maxY = math.min(y1, y2, y3, y4), math.max(y1, y2, y3, y4)
	end
	local centerX, centerY = (minX + maxX) / 2, (minY + maxY) / 2
	if outside(centerX, centerY, maxX - minX, maxY - minY) then
		return
	end

	local color, alpha = bit32.band(c1, 0xffffff), bit32.rshift(c1, 24) * (255 / 254) / 255
	if bit32.rshift(mix, 24) ~= 0 then
		color, alpha = tint(list, c1, mix)
	elseif alpha > 1 then
		alpha = 1
	end
	if c2 ~= c1 or c3 ~= c1 or c4 ~= c1 then
		-- The average of the four, each weighed by its alpha, so that a clear corner gives no color.
		local red, g, b, sum = 0, 0, 0, 0
		for _, c in { c1, c2, c3, c4 } do
			local tinted, a = tint(list, c, mix)
			red += bit32.extract(tinted, 0, 8) * a
			g += bit32.extract(tinted, 8, 8) * a
			b += bit32.extract(tinted, 16, 8) * a
			sum += a
		end
		if sum > 0 then
			color = bit32.bor(
				math.round(red / sum),
				bit32.lshift(math.round(g / sum), 8),
				bit32.lshift(math.round(b / sum), 16)
			)
		end
		alpha = sum / 4
	end
	if alpha <= 0 then
		return
	end

	-- Texture coordinates that span nothing show one color: the texture isn't seen.
	local plain = u1 == u3 or v1 == v3
	if plain and self.edge > 0 then
		self.shields:add(x1, y1, x2, y2, x3, y3, x4, y4, color)
		return
	end
	if
		plain
		and (c2 ~= c1 or c4 ~= c1)
		and self.into == nil
		and (self.backend :: any).runs
		and apart(c1, if c2 ~= c1 then c2 else c4)
	then
		local done = false
		if c1 == c4 and c2 == c3 then
			done = ramp(self, list, x1, y1, x4, y4, x3, y3, x2, y2, c1, c2, mix)
		elseif c1 == c2 and c3 == c4 then
			done = ramp(self, list, x1, y1, x2, y2, x3, y3, x4, y4, c1, c4, mix)
		end
		if done then
			return
		end
	end
	alpha *= self.fade
	if plain then
		-- As shape begins, which has no need of a table when nothing cuts it.
		local x: number?, y, width, height, rotation = centerX, centerY, maxX - minX, maxY - minY, 0
		if not upright then
			x, y, width, height, rotation = Shapes.box(x1, y1, x2, y2, x3, y3, x4, y4)
		end
		if x ~= nil and not self.scissored then
			local cut = self.cut
			cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
			local halfX, halfY = (maxX - minX) / 2, (maxY - minY) / 2
			if mayWait(self, halfX, halfY) then
				piece(self, centerX, centerY, halfX, halfY, x, y, rotation % 360, width, height, color, alpha, 0)
				return
			end
			local level = levelsFor(self):put(centerX, centerY, halfX, halfY)
			show(self, rectPool(self), x, y, level, rotation % 360, width, height, false, false, color, alpha)
		else
			self:shape(x1, y1, x2, y2, x3, y3, x4, y4, color, alpha, true)
		end
		return
	end
	local look = if list.looked then list:look(i) else nil
	local texture = list.sources[r + 1]
	local key = u1 * 65536 + v1 * 256 + u3 * 16 + v3
	if look == nil and texture ~= nil then
		-- A letter, as nearly all of the interface's are, or an image, that was seen before.
		local all = self.printed[texture]
		local known = if all ~= nil then all[key] else nil
		if known ~= nil and known.u == u1 and known.v == v1 and known.u2 == u3 and known.v2 == v3 then
			local x: number?, y, width, height = centerX, centerY, maxX - minX, maxY - minY
			local rotation, flipped = 0, false
			if not upright then
				x, y, width, height, rotation, flipped = Shapes.box(x1, y1, x2, y2, x3, y3, x4, y4)
				rotation %= 360
			end
			if x ~= nil then
				local flipX, flipY = false, false
				if known.image then
					-- As below.
					flipX, flipY = u3 < u1, flipped ~= (v1 < v3)
				end
				local level: number
				if self.scissored then
					local left: boolean, inX: number, inY: number
					left, inX, inY, width, height = clipped(self, known.pool.look.kind, x, y, width, height, rotation)
					if not left then
						return
					end
					if known.pool == self.rects then
						-- A line: the atlas's white pixel.
						plainRect(self, inX, inY, width, height, rotation, color, alpha)
						return
					end
					level = levelsFor(self):place(inX, inY, width, height, rotation)
					show(self, known.pool, inX, inY, level, rotation, width, height, flipX, flipY, color, alpha)
				else
					local cut = self.cut
					cut[1], cut[2], cut[3], cut[4] = 0, 0, 0, 0
					local halfX, halfY = (maxX - minX) / 2, (maxY - minY) / 2
					if known.pool == self.rects and mayWait(self, halfX, halfY) then
						piece(self, centerX, centerY, halfX, halfY, x, y, rotation, width, height, color, alpha, 0)
						return
					end
					level = levelsFor(self):put(centerX, centerY, halfX, halfY)
					show(self, known.pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
				end
				return
			end
		end
	end
	texture = dressed(self, look, texture)
	local rect = Shapes.rect(x1, y1, x2, y2, x3, y3, x4, y4)
	if rect ~= nil and texture ~= nil and repeated(texture, u1, v1, u3, v3) then
		-- The first corner is the bottom left, where v is the larger of the two.
		local flipX, flipY = u3 < u1, rect.flipped ~= (v1 < v3)
		local x, y, width, height, rotation = rect.x, rect.y, rect.width, rect.height, rect.rotation % 360
		tiled(self, texture, nil, u1, v1, u3, v3, x, y, width, height, rotation, flipX, flipY, color, alpha)
		return
	end
	local pool: Pool? = nil
	do
		local shown = shownOf(self, texture, u1, v1, u3, v3)
		local part = shown.at
		pool = if part ~= nil
			then imagePool(self, shown.image :: string, part[1], part[2], part[3], part[4])
			else shown.pool
		local nameColor = self.options.nameColor
		if look ~= nil and look.nameStyle ~= nil and nameColor ~= nil then
			if pool ~= nil and pool.look.kind == "glyph" then
				color = nameColor(look.nameStyle) or color
			end
		end
		if rect == nil and pool ~= nil and pool.look.kind == "image" then
			rect = Shapes.near(x1, y1, x2, y2, x3, y3, x4, y4)
		end
	end
	if rect ~= nil then
		if pool == nil then
			return
		end
		if look == nil and texture ~= nil and texture.name ~= "framebuffer" then
			local all = self.printed[texture]
			if all == nil then
				all = {}
				self.printed[texture] = all
			end
			all[key] = { u = u1, v = v1, u2 = u3, v2 = v3, pool = pool, image = pool.look.kind == "image" }
		end
		local flipX, flipY = false, false
		if pool.look.kind == "image" then
			-- The first corner is the bottom left, where v is the larger of the two.
			flipX, flipY = u3 < u1, rect.flipped ~= (v1 < v3)
		end
		local rotation = rect.rotation % 360
		local left, x, y, width, height =
			clipped(self, pool.look.kind, rect.x, rect.y, rect.width, rect.height, rotation)
		if left and pool == self.rects then
			plainRect(self, x, y, width, height, rotation, color, alpha)
		elseif left then
			local level = levelsFor(self):place(x, y, width, height, rotation)
			show(self, pool, x, y, level, rotation, width, height, flipX, flipY, color, alpha)
		end
		return
	end
	self:shape(x1, y1, x2, y2, x3, y3, x4, y4, color, alpha, false)
end

-- Whether the lines that the parts of a shape have in common are covered.
local function joined(self: SpriteFrame): boolean
	local backend: any = self.backend
	return backend.joins ~= nil and backend:joins()
end

-- Covers the line that two parts of a shape have in common, at their level.
local function join(
	self: SpriteFrame,
	level: number,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	color: number,
	alpha: number
)
	local dx, dy = x2 - x1, y2 - y1
	-- What isn't opaque shows twice beside a gap. This clear, it is as much too solid there as it is too clear in the gap, and
	-- where that is much, it is thinner.
	local wide, clear = if alpha < 0.75 then 1 else JOIN, alpha / (2 - alpha)
	-- A little shorter, so that its corners stay within the shape.
	local long = math.sqrt(dx * dx + dy * dy) - (JOIN - 1)
	if long >= 1 then
		local rotation = math.deg(math.atan2(dy, dx)) % 360
		show(
			self,
			rectPool(self),
			(x1 + x2) / 2,
			(y1 + y2) / 2,
			level,
			rotation,
			long,
			wide,
			false,
			false,
			color,
			clear
		)
	end
end

-- Shows a quad of one color. loose: a segment of a ring may be a rectangle that covers a little more than it does, and one
-- of a line a rectangle with two small ends.
function SpriteFrame.shape(
	self: SpriteFrame,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	color: number,
	alpha: number,
	loose: boolean
)
	local rect = Shapes.rect(x1, y1, x2, y2, x3, y3, x4, y4)
	if rect == nil and loose then
		local covers: number
		rect, covers = Shapes.strip(x1, y1, x2, y2, x3, y3, x4, y4)
		if covers > COVERS and alpha < SOLID and self.options.together then
			-- Half clear, the corners of a square or a hexagon would be seen twice.
			rect = nil
		end
	end
	local ends: { { number } }? = nil
	if rect == nil and loose then
		ends = {}
		rect = Shapes.bar(ends :: { { number } }, x1, y1, x2, y2, x3, y3, x4, y4)
		if rect ~= nil then
			self:wedges(ends :: { { number } }, color, alpha)
		end
	end
	if rect ~= nil then
		local pool, rotation = rectPool(self), rect.rotation % 360
		local left, x, y, width, height = clipped(self, "rect", rect.x, rect.y, rect.width, rect.height, rotation)
		if left and self.options.together then
			plainRect(self, x, y, width, height, rotation, color, alpha)
		elseif left then
			local level = levelsFor(self):place(x, y, width, height, rotation)
			show(self, pool, x, y, level, rotation, width, height, false, false, color, alpha)
			-- Where a line's rectangle meets its ends.
			if ends ~= nil and rect.height >= 2 * JOIN and not self.scissored and joined(self) then
				for _, e in ends do
					join(self, level, e[3], e[4], e[5], e[6], color, alpha)
				end
			end
		end
		return
	end

	self:wedges({ { x1, y1, x2, y2, x3, y3, x4, y4 } }, color, alpha)
end

-- Convex shapes that don't cover each other, each of its points as x, y after x, y: one level for all of their triangles.
function SpriteFrame.wedges(self: SpriteFrame, shapes: { { number } }, color: number, alpha: number)
	local triangles, clip = self.triangles, self.clip
	table.clear(triangles)
	local joins: { { number } }? = if joined(self) then {} else nil
	local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
	for _, points in shapes do
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		for n = 1, #points, 2 do
			minX, maxX = math.min(minX, points[n]), math.max(maxX, points[n])
			minY, maxY = math.min(minY, points[n + 1]), math.max(maxY, points[n + 1])
		end
		left, bottom = math.min(left, minX), math.min(bottom, minY)
		right, top = math.max(right, maxX), math.max(top, maxY)
		if self.scissored and (minX < clip[1] or minY < clip[2] or maxX > clip[3] or maxY > clip[4]) then
			points = Shapes.within(points, clip)
		end
		-- One that is as thin as what would cover them stays as it is.
		local covered = if joins ~= nil and Shapes.thickness(points) >= 2 * JOIN then joins else nil
		for n = 5, #points, 2 do
			local x, y = points[n - 2], points[n - 1]
			Shapes.triangle(triangles, points[1], points[2], x, y, points[n], points[n + 1], covered)
			if covered ~= nil and n > 5 then
				table.insert(covered, { points[1], points[2], x, y })
			end
		end
	end
	if #triangles == 0 then
		return
	end
	local halfX, halfY = (right - left) / 2, (top - bottom) / 2
	if mayWait(self, halfX, halfY) then
		-- No backend of these has joins to cover.
		for _, t in triangles do
			local form, turned = if t.flipped then 2 else 1, t.rotation % 360
			piece(
				self,
				left + halfX,
				bottom + halfY,
				halfX,
				halfY,
				t.x,
				t.y,
				turned,
				t.width,
				t.height,
				color,
				alpha,
				form
			)
		end
		return
	end
	local level = levelsFor(self):put(left + halfX, bottom + halfY, halfX, halfY)
	local pool = poolOf(self, "\0triangle", "triangle", nil, 0, 0, 1, 1)
	for _, t in triangles do
		show(self, pool, t.x, t.y, level, t.rotation % 360, t.width, t.height, false, t.flipped, color, alpha)
	end
	if joins ~= nil then
		for _, line in joins do
			join(self, level, line[1], line[2], line[3], line[4], color, alpha)
		end
	end
end

-- Destroys at most so many sprites of one that shows nothing any more, for a host that has thousands to let go of. Gives how many more it could have:
-- above 0 they are all gone, and destroy() has only the rest to do.
function SpriteFrame.release(self: SpriteFrame, most: number): number
	abandon(self)
	local backend = self.backend
	for _, pool in self.order do
		local slots = pool.slots
		while #slots > 0 do
			if most <= 0 then
				return 0
			end
			backend:destroy((table.remove(slots) :: Slot).sprite)
			self.made -= 1
			most -= 1
		end
	end
	for _, key in self.keptOrder do
		local kept = self.kept[key]
		local standing = kept.standing
		if standing ~= nil then
			local made = standing.made
			standing:release(most)
			most -= made - standing.made
		end
		most = kept.frame:release(most)
	end
	return most
end

-- Destroys at most so many of the sprites that the last frame didn't show, but leaves some for the next one. Gives how many more it could have: above 0 it is
-- done. For a host that shows it seldom: without this they go once so many frames were shown (keep).
function SpriteFrame.trim(self: SpriteFrame, most: number, leaves: number): number
	local backend, waiting = self.backend, -leaves
	for _, pool in self.order do
		waiting += #pool.slots - pool.used
	end
	for _, pool in self.order do
		local slots = pool.slots
		while waiting > 0 and #slots > pool.used do
			if most <= 0 then
				return 0
			end
			backend:destroy((table.remove(slots) :: Slot).sprite)
			self.made -= 1
			most -= 1
			waiting -= 1
		end
	end
	return most
end

-- Destroys every sprite. spares: others will be made soon (Backend.spare).
function SpriteFrame.destroy(self: SpriteFrame, spares: boolean?)
	abandon(self)
	self.spareOld = nil
	local backend = self.backend
	local destroy: any = if spares then backend.spare or backend.destroy else backend.destroy
	if self.boards ~= nil then
		self.boards:destroy()
	end
	if self.herd ~= nil then
		self.herd:destroy()
	end
	for _, pool in self.order do
		for _, slot in pool.slots do
			destroy(backend, slot.sprite)
		end
	end
	for _, shot in self.shotOrder do
		-- A group is a sprite like any other here.
		for _, slot in shot.slots do
			backend:destroy(slot.sprite)
		end
	end
	table.clear(self.shots)
	table.clear(self.shotOrder)
	table.clear(self.leaving)
	table.clear(self.pools)
	table.clear(self.order)
	table.clear(self.fluids)
	table.clear(self.slicePools)
	table.clear(self.texts)
	table.clear(self.unread)
	self.textCount = 0
	table.clear(self.shown)
	table.clear(self.quick)
	table.clear(self.parts)
	table.clear(self.sliding)
	table.clear(self.printed)
	-- What was moved last, and what drew it: units of a world that may be gone.
	table.clear(self.moved)
	table.clear(self.ownedSlots)
	table.clear(self.ownedBy)
	table.clear(self.entities)
	self.ownedCount, self.entityCount, self.made = 0, 0, 0
	self.rects = nil
	for _, kept in self.kept do
		kept.frame:destroy()
		if kept.standing ~= nil then
			kept.standing:destroy()
		end
	end
	for _, standing in self.going do
		standing:destroy()
	end
	table.clear(self.going)
	self.first = true
	table.clear(self.kept)
	table.clear(self.keptOrder)
end

return SpriteFrame
