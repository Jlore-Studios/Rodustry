--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/ParticleRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: buffers for the arrays; its thread's work is done in update(); the host draws the points.

-- Many simple particles at once: round dots that move, slow down and change their size. Nothing in upstream uses it
-- yet.
--
-- The translation:
-- - Upstream moves the particles on another thread, after a frame has taken what the last pass made. Here that pass runs
--   at the end of update(), so a frame shows the same: the particles as they were a frame before.
-- - render() is a step of the draw list, { name = "points", count, vertices, scaling }: count dots from the buffer
--   vertices, 16 bytes each, x, y, size and color (an ABGR int's bits), all 32-bit. size times scaling is a dot's width
--   in pixels. It is solid to 0.43 of its width from the center and fades to nothing at 0.5. The buffer is this
--   module's, and update() writes the next frame's into it.
-- - count() reads countField.
local Core = require("../arc/Core")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rect = require("../arc/math/geom/Rect")
local Time = require("../arc/util/Time")
local Vars: any = require("../Vars")

local f32 = Num.f32
local readf32, writef32 = buffer.readf32, buffer.writef32

local maxParticles, maxParticlesPerFrame = 100_000, 25_000
-- Of floats: time, total lifetime, position xy, velocity xy, sizeFrom, sizeTo, color. TODO fade color?
local particleSize = 1 + 1 + 2 + 2 + 1 + 1 + 1
-- Of floats: xy, size, color.
local particleVertexSize = 2 + 1 + 1

local particleBytes, vertexBytes = particleSize * 4, particleVertexSize * 4

local globalDrag = f32(0.05)

local cullPadding = 8 * 3

local ParticleRenderer = {}
ParticleRenderer.__index = ParticleRenderer

export type ParticleRenderer = typeof(setmetatable(
	{} :: {
		data: buffer,
		countField: number,
		addBuffer: buffer,
		addCount: number,
		-- What is drawn, and how many dots.
		mesh: buffer,
		meshCount: number,
		-- What the last pass made of the particles, for the next frame.
		vertexBuffer: buffer,
		vertexCount: number,
	},
	ParticleRenderer
))

function ParticleRenderer.new(): ParticleRenderer
	return setmetatable({
		data = buffer.create(maxParticles * particleBytes),
		countField = 0,
		-- TODO should be smaller than data
		addBuffer = buffer.create(maxParticlesPerFrame * particleBytes),
		addCount = 0,
		mesh = buffer.create(maxParticles * vertexBytes),
		meshCount = 0,
		vertexBuffer = buffer.create(maxParticles * vertexBytes),
		vertexCount = 0,
	}, ParticleRenderer)
end

function ParticleRenderer.count(self: ParticleRenderer): number
	return self.countField
end

function ParticleRenderer.updateAndRender(self: ParticleRenderer)
	if not Vars.state:isPaused() then
		self:update()
	end

	self:render()
end

-- Moves the first count particles by delta ticks, and drops those whose time is up. Returns how many are left.
local function move(data: buffer, count: number, delta: number): number
	local head = count * particleBytes

	local dragValue = Num.max(f32(1 - f32(globalDrag * delta)), 0)

	local i = 0
	while i < head do
		local time_ = f32(readf32(data, i) + delta)
		writef32(data, i, time_)
		if time_ >= readf32(data, i + 4) then
			if head > particleBytes then
				-- swap head
				buffer.copy(data, i, data, head - particleBytes, particleBytes)
			end
			head -= particleBytes
		else
			-- velocity
			local vx, vy = readf32(data, i + 16), readf32(data, i + 20)
			writef32(data, i + 8, readf32(data, i + 8) + f32(vx * delta))
			writef32(data, i + 12, readf32(data, i + 12) + f32(vy * delta))
			writef32(data, i + 16, vx * dragValue)
			writef32(data, i + 20, vy * dragValue)
			i += particleBytes
		end
	end

	return head // particleBytes
end

local function buildVertices(self: ParticleRenderer)
	-- TODO: cull based on camera viewport
	local data, vertices = self.data, self.vertexBuffer

	for n = 0, self.countField - 1 do
		local i, at = n * particleBytes, n * vertexBytes
		local fin = Mathf.clamp(f32(readf32(data, i) / readf32(data, i + 4)))

		-- xy
		buffer.copy(vertices, at, data, i + 8, 8)
		-- size
		writef32(vertices, at + 8, Mathf.lerp(readf32(data, i + 24), readf32(data, i + 28), fin))
		-- color TODO: colorTo
		buffer.copy(vertices, at + 12, data, i + 32, 4)
	end

	self.vertexCount = self.countField
end

function ParticleRenderer.update(self: ParticleRenderer)
	-- append added particles to the queue
	local maxAdded = math.min(maxParticles - self.countField, self.addCount)
	-- if maxAdded is less than addCount, prioritize particles at the end of the array (most recent)
	local addOffset = self.addCount - maxAdded

	if maxAdded > 0 then
		buffer.copy(
			self.data,
			self.countField * particleBytes,
			self.addBuffer,
			addOffset * particleBytes,
			maxAdded * particleBytes
		)
	end

	self.countField += maxAdded
	self.addCount = 0

	-- uses data calculated from previous frame
	buffer.copy(self.mesh, 0, self.vertexBuffer, 0, self.vertexCount * vertexBytes)
	self.meshCount = self.vertexCount

	-- Upstream's updateAsync().
	self.countField = move(self.data, self.countField, Time.delta)
	buildVertices(self)
end

function ParticleRenderer.render(self: ParticleRenderer)
	Core.batch:call({
		name = "points",
		count = self.meshCount,
		vertices = self.mesh,
		scaling = f32(Core.graphics:getWidth() / Core.camera.width),
	})
end

-- color is packed, as Color.toFloatBits packs it.
function ParticleRenderer.add(
	self: ParticleRenderer,
	x: number,
	y: number,
	lifetime: number,
	vx: number,
	vy: number,
	sizeFrom: number,
	sizeTo: number,
	color: number
)
	local camera = Core.camera
	if
		self.addCount >= maxParticlesPerFrame
		-- ignore particles added not in the camera viewport
		-- TODO fast-moving offscreen particles won't show up.
		-- Upstream centers the viewport on the particle, not on the camera, so none is ever left out.
		or not Rect.contains(
			f32(f32(f32(x - f32(camera.width / 2)) - sizeFrom) - cullPadding),
			f32(f32(f32(y - f32(camera.height / 2)) - sizeFrom) - cullPadding),
			f32(f32(camera.width + f32(sizeFrom * 2)) + cullPadding * 2),
			f32(f32(camera.height + f32(sizeFrom * 2)) + cullPadding * 2),
			x,
			y
		)
	then
		return
	end

	local buf, i = self.addBuffer, self.addCount * particleBytes
	writef32(buf, i, 0)
	writef32(buf, i + 4, lifetime)
	writef32(buf, i + 8, x)
	writef32(buf, i + 12, y)
	writef32(buf, i + 16, vx)
	writef32(buf, i + 20, vy)
	writef32(buf, i + 24, f32(sizeFrom) * 2)
	writef32(buf, i + 28, f32(sizeTo) * 2)
	writef32(buf, i + 32, color)

	self.addCount += 1
end

return ParticleRenderer
