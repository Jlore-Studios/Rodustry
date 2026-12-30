--!strict
--!native
-- Rodustry: derived from Mindustry core/assets/shaders/planet.vert at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a color for each tile in place of a shader; clouds.vert, unlit.vert and unlitwhite.vert too.
-- A planet's mesh as tiles, and the color of each: what upstream's planet.vert, clouds.vert, unlit.vert and
-- unlitwhite.vert make of it. MeshBuilder gives every corner of a tile the same normal and color, and the shaders work by
-- those, so a tile has one color, but for the glint of the light, which is taken at its middle.
--
--   local globe = Globe.of(step, rest)                    a mesh's step (arc/graphics/Mesh), whose mesh has normals or none
--   globe:shade(name, uniforms, first, count, changed, least)    works out the colors of count tiles from first, from 0
--
-- A color is red + green * 256 + blue * 65536, of what the screen would show, and changed(tile, color) hears of each that
-- isn't what it was, by more than least of 255 in red, green or blue, if that is given.
local Globe = {}
Globe.__index = Globe

local readf32, readu8, readu16 = buffer.readf32, buffer.readu8, buffer.readu16
local abs, clamp, floor, max, min, sqrt = math.abs, math.clamp, math.floor, math.max, math.min, math.sqrt

-- A tile's numbers: its middle, its normal, its color and what it glows with, all but the first two from 0 to 1.
local STRIDE = 14
local DIFFUSE = 0.01
local CORNERS_AT_ONCE = 4000

export type Globe = typeof(setmetatable(
	{} :: {
		-- Three numbers for each corner.
		positions: { number },
		corners: number,
		-- Three corners, from 0, for each triangle, and the tile it is of, from 0.
		triangles: { number },
		triangleTiles: { number },
		tiles: { number },
		count: number,
		-- The colors as they were told, or -1.
		told: { number },
		-- How far the corners are from the middle, on average and at most.
		radius: number,
		reach: number,
		-- The first tile's alpha: a mesh has one.
		alpha: number,
	},
	Globe
))

-- Where an attribute is in a vertex, or nil.
local function find(attributes: { any }, alias: string): number?
	local at = 0
	for _, attribute in attributes do
		if attribute.alias == alias then
			return at
		end
		at += attribute.size
	end
	return nil
end

-- rest is called every so many corners, for who lets a frame go by there: Serpulo's 40,000 take longer than a frame has.
function Globe.of(step: any, rest: (() -> ())?): Globe
	local data, size, indices = step.vertices, step.mesh.vertexSize, step.indices
	local attributes = step.mesh.attributes
	local normalAt, colorAt, glowAt =
		find(attributes, "a_normal"), find(attributes, "a_color"), find(attributes, "a_emissive")
	local corners = step.vertexCount
	local positions = table.create(corners * 3, 0)
	local tileOf = table.create(corners, 0)
	local tiles: { number } = {}
	local count, members = 0, 0
	local sum, reach = 0, 0
	local base = 0

	local function close()
		if members > 0 then
			for n = 1, 3 do
				tiles[base + n] /= members
			end
		end
	end

	for i = 0, corners - 1 do
		if rest ~= nil and i % CORNERS_AT_ONCE == CORNERS_AT_ONCE - 1 then
			rest()
		end
		local at = i * size
		local x, y, z = readf32(data, at), readf32(data, at + 4), readf32(data, at + 8)
		positions[i * 3 + 1], positions[i * 3 + 2], positions[i * 3 + 3] = x, y, z
		local length = sqrt(x * x + y * y + z * z)
		sum += length
		reach = max(reach, length)

		-- A tile goes on for as long as all but the place stays the same.
		local same = i > 0
		if same then
			for byte = at + 12, at + size - 4, 4 do
				if buffer.readu32(data, byte) ~= buffer.readu32(data, byte - size) then
					same = false
					break
				end
			end
		end
		if not same then
			close()
			base, members = count * STRIDE, 0
			count += 1
			for n = 1, STRIDE do
				tiles[base + n] = 0
			end
			if normalAt ~= nil then
				tiles[base + 4] = readf32(data, at + normalAt)
				tiles[base + 5] = readf32(data, at + normalAt + 4)
				tiles[base + 6] = readf32(data, at + normalAt + 8)
			end
			for n = 0, 3 do
				tiles[base + 7 + n] = if colorAt ~= nil then readu8(data, at + colorAt + n) / 255 else 1
				tiles[base + 11 + n] = if glowAt ~= nil then readu8(data, at + glowAt + n) / 255 else 0
			end
		end
		members += 1
		tiles[base + 1] += x
		tiles[base + 2] += y
		tiles[base + 3] += z
		tileOf[i + 1] = count - 1
	end
	close()

	local first, much = step.offset, step.count
	local triangles, triangleTiles = table.create(much, 0), table.create((much + 2) // 3, 0)
	for n = 0, much - 1 do
		if rest ~= nil and n % (CORNERS_AT_ONCE * 10) == CORNERS_AT_ONCE * 10 - 1 then
			rest()
		end
		local corner = if indices ~= nil then readu16(indices, (first + n) * 2) else first + n
		triangles[n + 1] = corner
		if n % 3 == 0 then
			triangleTiles[n // 3 + 1] = tileOf[corner + 1]
		end
	end

	return setmetatable({
		positions = positions,
		corners = corners,
		triangles = triangles,
		triangleTiles = triangleTiles,
		tiles = tiles,
		count = count,
		told = table.create(count, -1),
		radius = if corners > 0 then sum / corners else 0,
		reach = reach,
		alpha = if count > 0 then tiles[10] else 1,
	}, Globe)
end

local function pack(r: number, g: number, b: number): number
	-- What the screen shows: from 0 to 1, NaN being 0.
	return floor(clamp(if r == r then r else 0, 0, 1) * 255 + 0.5)
		+ floor(clamp(if g == g then g else 0, 0, 1) * 255 + 0.5) * 256
		+ floor(clamp(if b == b then b else 0, 0, 1) * 255 + 0.5) * 65536
end

-- Whether a color isn't what it was, or one of its three parts isn't by more than most.
local function apart(was: number, now: number, most: number): boolean
	if was == now then
		return false
	end
	return most == 0
		or was < 0
		or abs(was % 256 - now % 256) > most
		or abs(was // 256 % 256 - now // 256 % 256) > most
		or abs(was // 65536 - now // 65536) > most
end

function Globe.shade(
	self: Globe,
	name: string,
	uniforms: any,
	first: number,
	count: number,
	changed: (tile: number, color: number) -> (),
	least: number?
)
	local most = least or 0
	local tiles, told = self.tiles, self.told
	local last = min(first + count, self.count) - 1
	if name ~= "planet" and name ~= "clouds" then
		local white = name == "unlitwhite"
		for tile = first, last do
			local at = tile * STRIDE
			local color = if white then 0xffffff else pack(tiles[at + 7], tiles[at + 8], tiles[at + 9])
			if told[tile + 1] ~= color then
				told[tile + 1] = color
				changed(tile, color)
			end
		end
		return
	end

	local light, ambient = uniforms.u_lightdir, uniforms.u_ambientColor
	local lx, ly, lz = light[1], light[2], light[3]
	local ar, ag, ab = ambient[1], ambient[2], ambient[3]
	local planet = name == "planet"
	local eye, m, emits = uniforms.u_campos, uniforms.u_trans, uniforms.u_emissive
	for tile = first, last do
		local at = tile * STRIDE
		local nx, ny, nz = tiles[at + 4], tiles[at + 5], tiles[at + 6]
		local facing = nx * lx + ny * ly + nz * lz
		local lit = DIFFUSE + clamp((facing + 1) / 2, 0, 1)
		local r, g, b = tiles[at + 7], tiles[at + 8], tiles[at + 9]
		local sr, sg, sb
		if planet then
			local specular = 0
			local shine = 1 - tiles[at + 10]
			if shine > 0 then
				-- reflect(normal, light) = normal - 2 * dot(light, normal) * light
				local rx, ry, rz = nx - 2 * facing * lx, ny - 2 * facing * ly, nz - 2 * facing * lz
				local x, y, z = tiles[at + 1], tiles[at + 2], tiles[at + 3]
				local ex = eye[1] - (m[1] * x + m[5] * y + m[9] * z + m[13])
				local ey = eye[2] - (m[2] * x + m[6] * y + m[10] * z + m[14])
				local ez = eye[3] - (m[3] * x + m[7] * y + m[11] * z + m[15])
				local factor = (rx * ex + ry * ey + rz * ez)
					/ sqrt((rx * rx + ry * ry + rz * rz) * (ex * ex + ey * ey + ez * ez))
				if factor > 0 then
					specular = factor ^ 40 * shine
				end
			end
			sr, sg, sb = (ar + specular) * lit, (ag + specular) * lit, (ab + specular) * lit
			local glow = tiles[at + 14] * emits
			if glow > 0 then
				glow *= min(max(0, (1 - sr) * 1.2) ^ 3, 1.1)
				r += (tiles[at + 11] - r) * glow
				g += (tiles[at + 12] - g) * glow
				b += (tiles[at + 13] - b) * glow
				sr += (1 - sr) * glow
				sg += (1 - sg) * glow
				sb += (1 - sb) * glow
			end
		else
			sr, sg, sb = ar * lit, ag * lit, ab * lit
		end
		local color = pack(r * sr, g * sg, b * sb)
		if apart(told[tile + 1], color, most) then
			told[tile + 1] = color
			changed(tile, color)
		end
	end
end

return Globe
