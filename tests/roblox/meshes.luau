--!strict
-- Rodustry: original file (GPL-3.0).
-- EditableMeshes for the specs of the planets: an AssetService (pixels.luau) that also makes meshes that hold what they
-- are told, and parts for them, with Roblox's limits.
--
--   local service = meshes.service()
--   service.meshes[mesh] = true      the meshes made that are not destroyed: vertices, colors, alphas, faces, of
--   service.meshOf[part]             the mesh a part was made for
--   service.room = 3                 how many more meshes there is memory for: any number, if nil
--   service.most                     the most megabytes that meshes and images took at once. Studio was seen to count 10 for
--                                    a mesh that can grow, however small, and half a kilobyte for each triangle of another
local assert = require("../assert")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")

local meshes = {}

local function newMesh(service: any): any
	local mesh: any =
		{ vertices = {}, colors = {}, alphas = {}, faces = {}, of = {}, set = 0, moved = 0, FixedSize = false }
	service.meshes[mesh] = true
	local function alive()
		assert.truthy(service.meshes[mesh], "the mesh is destroyed")
	end
	local function grows()
		alive()
		assert.truthy(not mesh.FixedSize, "the mesh has a fixed size")
	end
	function mesh.AddVertex(_self: any, at: any): number
		grows()
		table.insert(mesh.vertices, at)
		assert.truthy(#mesh.vertices <= 60000, "a mesh has 60,000 vertices at most")
		return #mesh.vertices
	end
	function mesh.AddColor(_self: any, color: any, alpha: number): number
		grows()
		table.insert(mesh.colors, color)
		mesh.alphas[#mesh.colors] = alpha
		return #mesh.colors
	end
	function mesh.AddTriangle(_self: any, a: number, b: number, c: number): number
		grows()
		for _, vertex in { a, b, c } do
			assert.truthy(mesh.vertices[vertex] ~= nil, "no such vertex")
		end
		table.insert(mesh.faces, { a, b, c })
		assert.truthy(#mesh.faces <= 20000, "a mesh has 20,000 triangles at most")
		return #mesh.faces
	end
	function mesh.SetFaceColors(_self: any, face: number, colors: { number })
		alive()
		assert.equal(#colors, 3)
		for _, color in colors do
			assert.truthy(mesh.colors[color] ~= nil, "no such color")
		end
		mesh.of[face] = colors
	end
	function mesh.SetColor(_self: any, id: number, color: any)
		alive()
		assert.truthy(mesh.colors[id] ~= nil, "no such color")
		mesh.colors[id] = color
		mesh.set += 1
	end
	function mesh.SetColorAlpha(_self: any, id: number, alpha: number)
		alive()
		assert.truthy(mesh.colors[id] ~= nil, "no such color")
		assert.truthy(alpha >= 0 and alpha <= 1, "an alpha is from 0 to 1")
		mesh.alphas[id] = alpha
		mesh.set += 1
	end
	function mesh.SetPosition(_self: any, vertex: number, at: any)
		alive()
		assert.truthy(mesh.vertices[vertex] ~= nil, "no such vertex")
		mesh.vertices[vertex] = at
		mesh.moved += 1
	end
	mesh.RemoveUnused = grows
	function mesh.Destroy()
		alive()
		service.meshes[mesh] = nil
	end
	return mesh
end

-- contents: a host's (host.luau), which knows an object by its Content.
function meshes.service(contents: { [any]: any }): any
	local service: any = pixels.service()
	service.meshes, service.meshOf, service.room, service.most = {}, {}, nil, 0
	local images = service.used
	function service.used(): number
		local sum = images()
		for mesh in service.meshes do
			sum += if mesh.FixedSize then #mesh.faces / 2048 else 10
		end
		return sum
	end
	function service.CreateEditableMesh(_self: any): any
		if service.room ~= nil then
			if service.room == 0 then
				return nil
			end
			service.room -= 1
		end
		local mesh = newMesh(service)
		service.most = math.max(service.most, service.used())
		return mesh
	end
	function service.CreateEditableMeshAsync(_self: any, content: any, options: any): any
		assert.equal(options, { FixedSize = true })
		for object, made in contents do
			if made == content then
				assert.truthy(service.meshes[object], "the mesh is destroyed")
				local mesh = newMesh(service)
				for _, name in { "vertices", "colors", "alphas", "faces", "of" } do
					mesh[name] = table.clone(object[name])
				end
				mesh.FixedSize = true
				service.most = math.max(service.most, service.used())
				return mesh
			end
		end
		error("no such content")
	end
	function service.CreateMeshPartAsync(_self: any, content: any, _options: any): any
		for object, made in contents do
			if made == content then
				local part = roblox.Instance.new("MeshPart")
				service.meshOf[part] = object
				return part
			end
		end
		error("no such content")
	end
	return service
end

return meshes
