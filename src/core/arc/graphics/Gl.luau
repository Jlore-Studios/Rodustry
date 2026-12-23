--!strict
-- Rodustry: original file (GPL-3.0).
-- OpenGL, as far as the ported drawing code calls it, in the place of Arc's Gl (tracker reason gl-rendering). There is
-- no GL here: a call is a step of the draw list, Core.batch:call (src/view/DrawList), for the host to do in its own way.
-- The names and the numbers are OpenGL's.
--
-- The steps: { name = "gl", call = string, ... }
--   "enable" and "disable"   cap is depthTest, cullFaceCap or blend.
--   "depthMask"              flag: whether what is drawn from here on writes its depth.
--   "cullFace"               mode is back: which side of a triangle isn't drawn while cullFaceCap is on.
--   "clear"                  mask, bits of colorBufferBit, depthBufferBit and stencilBufferBit. The last is of what the
--                            steps "begin" to "end" of a stencil draw (DrawList.STENCIL): an empty one.
--   "viewport"               x, y, width, height: where what is drawn from here on goes, in pixels from the bottom left
--                            of what is drawn into, sprites too. The projection's rectangle fills it.
--   "blend"                  blending, a Blending: what is drawn on goes over what is there by its factors.
--   "bindTexture"            texture, which the meshes from here on show (their shader's sampler).
-- A mesh is drawn by the step "mesh" (Mesh.render), with these as they are then. Sprites come with a blending of their
-- own, and their batch says what else they need.
--
-- Upstream's Gl leaves out a call that changes nothing. This one doesn't, so a frame's list says all it needs.
local Core = require("../Core")

local Gl = {
	points = 0x0000,
	lines = 0x0001,
	lineLoop = 0x0002,
	lineStrip = 0x0003,
	triangles = 0x0004,
	triangleStrip = 0x0005,
	triangleFan = 0x0006,

	depthBufferBit = 0x00000100,
	stencilBufferBit = 0x00000400,
	colorBufferBit = 0x00004000,

	back = 0x0405,
	-- Gl.cullFace, the capability. The method has the name.
	cullFaceCap = 0x0B44,
	depthTest = 0x0B71,
	blend = 0x0BE2,

	float = 0x1406,
	unsignedByte = 0x1401,
}

function Gl.enable(cap: number)
	Core.batch:call({ name = "gl", call = "enable", cap = cap })
end

function Gl.disable(cap: number)
	Core.batch:call({ name = "gl", call = "disable", cap = cap })
end

function Gl.depthMask(flag: boolean)
	Core.batch:call({ name = "gl", call = "depthMask", flag = flag })
end

function Gl.cullFace(mode: number)
	Core.batch:call({ name = "gl", call = "cullFace", mode = mode })
end

function Gl.clear(mask: number)
	Core.batch:call({ name = "gl", call = "clear", mask = mask })
end

function Gl.viewport(x: number, y: number, width: number, height: number)
	Core.batch:call({ name = "gl", call = "viewport", x = x, y = y, width = width, height = height })
end

-- Blending.apply().
function Gl.blending(blending: any)
	Core.batch:call({ name = "gl", call = "blend", blending = blending })
end

-- Texture.bind(), of a Texture or a Cubemap ({ name = the folder of its six sides }).
function Gl.bindTexture(texture: any)
	Core.batch:call({ name = "gl", call = "bindTexture", texture = texture })
end

return Gl
