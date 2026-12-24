--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/Draw.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on arguments; Gl's part goes to the batch; floats aren't rounded.

-- The drawing calls everything uses: they go to Core.batch, which a host sets (src/view/DrawList). Statics, as
-- upstream's are.
--
-- The translation:
--   - Positions and sizes are what upstream's floats work out to, but in doubles: a sprite's place on the screen
--     needs no 32-bit rounding, and the draw list stores floats. The specs hold them to Java's within a tolerance, and
--     colors exactly.
--   - rect's overloads are one method, told apart by how many arguments follow the region (a TextureRegion or a
--     String), and by whether the first is a number or a Position. rect() alone fills the camera with white.
--   - color's are one: (), (packed float), (Color), (Color, alpha), (a, b, s), (a, b, c, progress), (r, g, b) and
--     (r, g, b, a). color(int rgba) is colorInt. mixcol's are one too: (), (packed float), (Color, a), (a, b, prog).
--   - scl's methods keep their name, and the field scl is sclField (CLAUDE.md, rule 3).
--   - z() reads the layer, z(z) sets it. shader() and shader(nil) both clear the shader, as in Java.
--   - blit and the stencil steps, which use Gl directly, go to the batch's blit and stencil.
--   - A FrameBuffer is anything with a getTexture method. fbo takes one, or a texture.
--   - What a frame calls thousands of times (color, mixcol, alpha, reset, rect, z) reads and sets the batch's colorPacked,
--     mixColorPacked and zField itself. Batch's getters and setters of them do nothing else, and no batch has its own.
local Blending = require("../Blending")
local Color = require("../Color")
local Core = require("../../Core")
local Lines -- loaded on first use: Lines needs Draw
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Texture = require("../Texture")
local Tmp = require("../../util/Tmp")

local band, rshift = bit32.band, bit32.rshift
local floor = math.floor
local readf32, writef32, writeu8 = buffer.readf32, buffer.writef32, buffer.writeu8
local f32 = Num.f32
local clamp, toFloatBits = Mathf.clamp, Color.toFloatBits
local WHITE, CLEAR = Color.whiteFloatBits, Color.clearFloatBits

-- A packed color's bytes: red, green, blue, alpha.
local bytes = buffer.create(4)

local Draw = {}

local carr: { any } = table.create(3)
local vertices: { number } = table.create(24, 0)
local zTransformer: ((number) -> number)? = nil
local actualZ = 0
local retColor, retPackedColor = Color.new(), Color.new()

-- The size of a sprite's pixel in world units. A client sets it from the atlas (1 / the scale marker's width).
Draw.sclField = 1
Draw.xscl, Draw.yscl = 1, 1

-- blit(shader): draws over the whole screen with a shader. blit(texture or framebuffer, shader): draws a texture so.
-- This does not use a spritebatch!
function Draw.blit(a: any, shader: any)
	if shader == nil then
		Core.batch:blit(nil, a)
	elseif Texture.instanceOf(a) then
		Core.batch:blit(a, shader)
	else
		Core.batch:blit(a:getTexture(), shader)
	end
end

-- batch(nextBatch): draws into another batch from now on. batch(nextBatch, run): while run runs.
function Draw.batch(nextBatch: any, run: (() -> ())?)
	if run == nil then
		Draw.flush()
		Core.batch = nextBatch
		return
	end
	local prev = Core.batch
	prev:flush()

	Core.batch = nextBatch
	-- The port's: where a batch without a list of its own sends its steps (g3d/PlaneBatch3D).
	nextBatch.outer = prev

	run()

	nextBatch:flush()
	Core.batch = prev
end

function Draw.stencil(stencil: () -> (), contents: () -> ())
	Draw.beginStencil()

	stencil()

	Draw.beginStenciled()

	contents()

	Draw.endStencil()
end

function Draw.beginStencil()
	Draw.flush()
	Core.batch:stencil("begin")
end

function Draw.beginStenciled()
	Draw.flush()
	Core.batch:stencil("contents")
end

function Draw.endStencil()
	Draw.flush()
	Core.batch:stencil("end")
end

function Draw.scl(nxscl: number?, nyscl: number?)
	if nxscl == nil then
		Draw.xscl, Draw.yscl = 1, 1
	else
		Draw.xscl = nxscl
		Draw.yscl = if nyscl == nil then nxscl else nyscl
	end
end

function Draw.getShader(): any
	return Core.batch:getShader()
end

function Draw.shader(shader: any, apply: boolean?)
	Core.batch:setShader(shader, apply)
end

-- Note that sorting is disabled by default, even if it is supported.
function Draw.sort(sort: boolean)
	Core.batch:setSort(sort)
end

-- Sets a Z-transformer function that will modify subsequent calls to Draw.z. Yep, this is as terrible as it sounds.
function Draw.zTransform(f: ((number) -> number)?)
	zTransformer = f
end

-- z(): the layer. z(z): sets it. Note that this does nothing on most Batch implementations.
function Draw.z(z: number?): number
	if z == nil then
		return actualZ
	end
	-- f32, written out: a frame sets thousands of layers.
	writef32(bytes, 0, z)
	actualZ = readf32(bytes, 0)
	local layer = if zTransformer == nil then actualZ else f32(zTransformer(actualZ))
	local batch = Core.batch
	if batch.zField ~= layer then
		batch:z(layer)
	end
	return actualZ
end

function Draw.getColorAlpha(): number
	return f32(rshift(Color.floatToIntColor(Core.batch:getPackedColor()), 24) / 255)
end

function Draw.getColorPacked(): number
	return Core.batch:getPackedColor()
end

function Draw.getMixColorPacked(): number
	return Core.batch:getPackedMixColor()
end

function Draw.getColor(): Color.Color
	return retColor:abgr8888(Core.batch:getPackedColor())
end

function Draw.getMixColor(): Color.Color
	return retPackedColor:abgr8888(Core.batch:getPackedMixColor())
end

-- mixcol(): none. mixcol(packed). mixcol(color, a). mixcol(a, b, prog).
function Draw.mixcol(a: any, b: any, prog: number?)
	local batch = Core.batch
	if a == nil then
		batch.mixColorPacked = CLEAR
	elseif type(a) == "number" then
		batch.mixColorPacked = a
	elseif prog == nil then
		batch.mixColorPacked = toFloatBits(a.r, a.g, a.b, clamp(f32(b :: number)))
	else
		batch.mixColorPacked = toFloatBits(Tmp.c1:set(a):lerp(b, f32(prog)))
	end
end

-- tint(color): the color, with the alpha that is set. tint(a, b, s): from a to b.
function Draw.tint(a: Color.Color, b: Color.Color?, s: number?)
	if b == nil then
		Core.batch:setPackedColor(Color.toFloatBits(a.r, a.g, a.b, Draw.getColorAlpha()))
		return
	end
	Tmp.c1:set(a):lerp(b, f32(s :: number))
	Tmp.c1.a = Draw.getColorAlpha()
	Draw.color(Tmp.c1)
end

function Draw.colorMul(color: Color.Color, mul: number)
	mul = f32(mul)
	Draw.color(f32(color.r * mul), f32(color.g * mul), f32(color.b * mul), 1)
end

-- color(): white. color(packed). color(color). color(color, alpha). color(a, b, s): mixes colors.
-- color(a, b, c, progress): mixes three. color(r, g, b) and color(r, g, b, a).
function Draw.color(a: any, b: any, c: any, d: number?)
	local batch = Core.batch
	if a == nil then
		batch.colorPacked = WHITE
	elseif type(a) == "number" then
		if b == nil then
			batch.colorPacked = a
		else
			batch.colorPacked = toFloatBits(f32(a), f32(b), f32(c), if d == nil then 1 else clamp(f32(d)))
		end
	elseif b == nil then
		batch.colorPacked = toFloatBits(a)
	elseif c == nil then
		batch.colorPacked = toFloatBits(a.r, a.g, a.b, clamp(f32(b)))
	elseif d == nil then
		-- Automatically mixes colors.
		batch.colorPacked = toFloatBits(Tmp.c1:set(a):lerp(b, f32(c)))
	else
		carr[1] = a
		carr[2] = b
		carr[3] = c
		batch.colorPacked = toFloatBits(Tmp.c1:lerp(carr, f32(d)))
	end
end

-- Java's color(int): an rgba8888 color.
function Draw.colorInt(color: number)
	Core.batch:setPackedColor(Tmp.c1:rgba8888(color):toFloatBits())
end

-- Lightness color, and alpha.
function Draw.colorl(l: number, a: number?)
	Draw.color(l, l, l, a)
end

function Draw.blend(blending: any)
	Core.batch:setBlending(if blending == nil then Blending.normal else blending)
end

function Draw.getBlend(): any
	return Core.batch:getBlending()
end

function Draw.reset()
	local batch = Core.batch
	batch.colorPacked = WHITE
	batch.mixColorPacked = CLEAR
	Draw.xscl, Draw.yscl = 1, 1
	if Lines == nil then
		Lines = (require :: any)("./Lines")
	end
	Lines.stroke(1)
end

function Draw.alpha(alpha: number)
	local batch = Core.batch
	-- The color's own bytes with another alpha, without its lowest bit, as intToFloatColor packs it.
	writef32(bytes, 0, batch.colorPacked)
	writeu8(bytes, 3, band(floor(f32(clamp(f32(alpha)) * 255)), 0xfe))
	batch.colorPacked = readf32(bytes, 0)
end

-- Draws a portion of a world-sized texture.
function Draw.fbo(texture: any, worldWidth: number, worldHeight: number, tilesize: number, offset: number?)
	if not Texture.instanceOf(texture) then
		texture = texture:getTexture()
	end
	local off = if offset == nil then 0 else offset
	local camera = Core.camera
	local ww, wh = worldWidth * tilesize, worldHeight * tilesize
	local x, y = camera.position.x + off, camera.position.y + off
	local width, height = camera.width + camera.margin * 2, camera.height + camera.margin * 2
	local u, v = f32((x - width / 2) / ww), f32((y - height / 2) / wh)
	local u2, v2 = f32((x + width / 2) / ww), f32((y + height / 2) / wh)

	Tmp.tr1:set(texture)
	Tmp.tr1:set(u, v2, u2, v)

	Draw.rect(Tmp.tr1, camera.position.x, camera.position.y, width, height)
end

-- On a sorting or queued batch implementation, this treats everything inside the runnable as one unit. Thus, it can be
-- used to set shaders and do other special state.
function Draw.draw(z: number, run: () -> ())
	Draw.z(z)
	Core.batch:drawRunnable(run)
end

-- drawRange(z, begin, end) or drawRange(z, range, begin, end): applies runnables for the begin and end of a specific Z
-- value. Useful for framebuffers or batched shader begin/ends.
function Draw.drawRange(z: number, a: any, b: any, c: any)
	local range, first, last = a, b, c
	if c == nil then
		range, first, last = f32(0.001), a, b
	end
	Draw.draw(z - range, first)
	Draw.draw(z + range, last)
end

function Draw.quad(
	region: any,
	x1: number,
	y1: number,
	c1: number,
	x2: number,
	y2: number,
	c2: number,
	x3: number,
	y3: number,
	c3: number,
	x4: number,
	y4: number,
	c4: number
)
	local batch = Core.batch
	local mcolor = batch:getPackedMixColor()
	local u, v, u2, v2 = region.u, region.v2, region.u2, region.v
	vertices[1], vertices[2], vertices[3], vertices[4], vertices[5], vertices[6] = x1, y1, c1, u, v, mcolor
	vertices[7], vertices[8], vertices[9], vertices[10], vertices[11], vertices[12] = x2, y2, c2, u, v2, mcolor
	vertices[13], vertices[14], vertices[15], vertices[16], vertices[17], vertices[18] = x3, y3, c3, u2, v2, mcolor
	vertices[19], vertices[20], vertices[21], vertices[22], vertices[23], vertices[24] = x4, y4, c4, u2, v, mcolor

	batch:drawVertices(region.texture, vertices, 0, 24)
end

-- rect(): fills a white quad to the camera. rect(region, x, y), then nothing, rotation, w and h, w, h and rotation, or
-- w, h, originX, originY and rotation. A Position may stand for x and y in all but the first and the last. x and y are
-- the center. The region is a TextureRegion or the name of one in the atlas.
function Draw.rect(region: any, x: any, y: any, a: number?, b: number?, c: number?, d: number?, e: number?)
	if region == nil then
		if x ~= nil then
			error("NullPointerException: Draw.rect of a null region", 2)
		end
		local camera = Core.camera
		local white = Core.atlas:white()
		Draw.rect(white, camera.position.x, camera.position.y, camera.width, camera.height)
		return
	end
	if type(region) == "string" then
		region = Core.atlas:find(region)
	end
	if type(x) ~= "number" then
		-- A Position: the rest move up one.
		x, y, a, b, c = (x :: any):getX(), (x :: any):getY(), y, a, b
	end
	local w, h: number, originX: number, originY: number, rotation: number = a :: any, 0, 0, 0, 0
	if b == nil then
		-- rect(region, x, y) or rect(region, x, y, rotation).
		local scl = region.scale * Draw.sclField -- region.scl()
		w = region.width * scl * Draw.xscl
		h = region.height * scl * Draw.yscl
		if a ~= nil then
			originX, originY, rotation = w / 2, h / 2, a
		end
	else
		h = b
		if d ~= nil then
			originX, originY, rotation = c :: number, d, e :: number
		elseif c ~= nil then
			originX, originY, rotation = w / 2, h / 2, c
		end
	end
	Core.batch:draw(region, x - w / 2, y - h / 2, originX, originY, w, h, rotation)
end

-- The port's: rectAt for each thing that something carries, w and h `size`: load has them (src/view/Board.luau's Load), and it is the
-- same one each time.
function Draw.carry(load: any, size: number)
	local count, items = load.count, load.items
	local batch = Core.batch
	if zTransformer == nil and batch.carry ~= nil and count > 0 and batch:carry(load, size) then
		Draw.z(items[count].at.z)
		return
	end
	for i = 1, count do
		local item = items[i]
		local at = item.at
		Draw.rectAt(at.z, item.region, at.x, at.y, size, size)
	end
end

-- The port's: rect(regions[frame + 1], x, y, w, h, rotation), of one that stands there and turns from picture to picture with all others
-- that have these regions and are of this kind. A batch that has them told once is DrawList.
function Draw.stand(
	owner: any,
	regions: { any },
	kind: number,
	frame: number,
	x: number,
	y: number,
	w: number,
	h: number,
	rotation: number
)
	local batch = Core.batch
	if
		zTransformer == nil
		and batch.stand ~= nil
		and batch:stand(owner, regions, kind, frame, x, y, w, h, rotation)
	then
		return
	end
	Draw.rect(regions[frame + 1], x, y, w, h, rotation)
end

-- The port's: z(z) and rect(region, x, y, w, h), in one call for the many small ones that have a layer each, as items on belts do.
function Draw.rectAt(z: number, region: any, x: number, y: number, w: number, h: number)
	local batch = Core.batch
	if zTransformer ~= nil or batch.drawAt == nil then
		Draw.z(z)
		Draw.rect(region, x, y, w, h)
		return
	end
	writef32(bytes, 0, z)
	actualZ = readf32(bytes, 0)
	batch:drawAt(region, x - w / 2, y - h / 2, w, h, actualZ)
end

function Draw.vert(texture: any, verts: { number }, offset: number, length: number)
	Core.batch:drawVertices(texture, verts, offset, length)
end

function Draw.flush()
	Core.batch:flush()
end

-- Discards any pending batched sprites.
function Draw.discard()
	Core.batch:discard()
end

-- proj(): the projection. proj(matrix) and proj(camera) set it, and proj(x, y, w, h) sets it to an orthographic one.
function Draw.proj(a: any, y: number?, w: number?, h: number?): any
	if a == nil then
		return Core.batch:getProjection()
	elseif type(a) == "number" then
		-- Through setProjection, so that a draw list hears of it. Upstream's batch reads its own matrix as it draws.
		Core.batch:setProjection(Core.batch:getProjection():setOrtho(a, y :: number, w :: number, h :: number))
	elseif a.mat ~= nil then
		Core.batch:setProjection(a.mat)
	else
		Core.batch:setProjection(a)
	end
	return nil
end

-- trans(): the transform. trans(matrix) sets it.
function Draw.trans(trans: any): any
	if trans == nil then
		return Core.batch:getTransform()
	end
	Core.batch:setTransform(trans)
	return nil
end

function Draw.wrap(texture: any): any
	Tmp.tr2:set(texture)
	return Tmp.tr2
end

-- rectv(region, x, y, width, height, tweaker), with a rotation, or an origin and a rotation, before the tweaker: a
-- rectangle whose corners the tweaker moves.
function Draw.rectv(region: any, x: number, y: number, width: number, height: number, a: any, b: any, c: any, d: any)
	local originX, originY, rotation, tweaker = width / 2, height / 2, 0, a
	if d ~= nil then
		originX, originY, rotation, tweaker = a, b, c, d
	elseif b ~= nil then
		rotation, tweaker = a, b
	end
	x -= width / 2
	y -= height / 2

	-- bottom left and top right corner points relative to origin
	local worldOriginX = x + originX
	local worldOriginY = y + originY
	local fx = -originX
	local fy = -originY
	local fx2 = width - originX
	local fy2 = height - originY

	-- rotate
	local cos = Mathf.cosDeg(f32(rotation))
	local sin = Mathf.sinDeg(f32(rotation))

	local x1 = cos * fx - sin * fy + worldOriginX
	local y1 = sin * fx + cos * fy + worldOriginY
	local x2 = cos * fx - sin * fy2 + worldOriginX
	local y2 = sin * fx + cos * fy2 + worldOriginY
	local x3 = cos * fx2 - sin * fy2 + worldOriginX
	local y3 = sin * fx2 + cos * fy2 + worldOriginY
	local x4 = x1 + (x3 - x2)
	local y4 = y3 - (y2 - y1)

	local v1 = Tmp.v1
	tweaker(v1:set(x1, y1))
	x1, y1 = v1.x, v1.y

	tweaker(v1:set(x2, y2))
	x2, y2 = v1.x, v1.y

	tweaker(v1:set(x3, y3))
	x3, y3 = v1.x, v1.y

	tweaker(v1:set(x4, y4))
	x4, y4 = v1.x, v1.y

	local color = Core.batch:getPackedColor()
	Draw.quad(region, x1, y1, color, x2, y2, color, x3, y3, color, x4, y4, color)
end

return Draw
