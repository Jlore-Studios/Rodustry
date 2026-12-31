--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets are meshes (roblox/client/render/Scene), and the images of a place without a screen make none. This gives a client those of standins,
-- which hold nothing and are counted, before it starts. Without them it draws the planets' map as where there is no memory for a mesh.
-- spreads: what makes them waits for the next frame where it does so in Roblox (Scene.pause). In tests all of it is made at once.
local standins = require("./standins")

local SPREAD = { ["roblox/client/render/Scene"] = true, ["roblox/client/Screen"] = true }

return function(client: any, spreads: boolean?)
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
	local waiting: { thread } = {}
	local function go(thread: thread, ...: any)
		local ok, fault = coroutine.resume(thread, ...)
		if not ok then
			error(debug.traceback(thread, tostring(fault)), 0)
		end
	end
	local function own(task: any): any
		return setmetatable({
			wait = function()
				table.insert(waiting, coroutine.running())
				coroutine.yield()
			end,
			spawn = function(what: any, ...: any)
				go(coroutine.create(what), ...)
			end,
		}, { __index = task })
	end
	function host.run(path: string, source: string, environment: { [string]: any }): any
		local name = string.gsub(path, "%.luau$", "")
		local spread = spreads == true and SPREAD[string.match(name, "roblox/client/.*$") or ""] == true
		if spread then
			environment.task = own(environment.task)
		end
		local module = run(path, (string.gsub(source, "([%w_%.]+):Cross%(", "vector.cross(%1, ")), environment)
		if spread and module.make ~= nil then
			local next = module.next
			function module.next(self: any)
				next(self)
				local threads = waiting
				waiting = {}
				for _, thread in threads do
					go(thread)
				end
			end
		end
		return module
	end
end
