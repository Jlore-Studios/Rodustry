--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets are meshes (roblox/client/render/Scene), and the images of a place without a screen make none. This gives a client those of standins,
-- which hold nothing and are counted, before it starts. Without them it draws the planets' map as where there is no memory for a mesh.
local standins = require("./standins")

return function(client: any)
	local pixels = client.load("tests/roblox/pixels")
	local service = pixels.service
	function pixels.service(): any
		local assets = service()
		function assets.CreateEditableMesh(): any
			return standins.mesh()
		end
		assets.CreateEditableMeshAsync = assets.CreateEditableMesh
		function assets.CreateMeshPartAsync(): any
			return standins.Instance.new("MeshPart")
		end
		return assets
	end
	-- A Vector3's methods can't be given to Luau's own vector.
	local host = client.load("tests/roblox/host")
	local run = host.run
	function host.run(path: string, source: string, environment: { [string]: any }): any
		return run(path, (string.gsub(source, "([%w_%.]+):Cross%(", "vector.cross(%1, ")), environment)
	end
end
