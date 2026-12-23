--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs a module of the Roblox layer under Lune: its source, with Lune's Roblox datatypes and Instances, a stand-in for
-- game's services, and a require that takes paths and Instances alike. Instances are real ones as far as Lune has them:
-- a class or a property that Roblox lacks is an error.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox: any = require("@lune/roblox")

local host = {}

-- An Instance path of the demo place (demo.project.json): WaitForChild walks it, and require takes it.
local function node(path: string): any
	return {
		path = path,
		WaitForChild = function(_self: any, name: string): any
			return node(`{path}/{name}`)
		end,
	}
end

local ROOTS = { RodustryShared = "roblox/shared", Rodustry = "src" }

-- What a test gives and sees: the services by name, workspace, what was warned, and the Content made of each object.
export type World = {
	services: { [string]: any },
	workspace: any,
	warnings: { string },
	contents: { [any]: any },
	load: (path: string) -> any,
}

function host.new(): World
	local loaded: { [string]: any } = {}
	local world: any = {}
	world.warnings = {}
	world.workspace = {}
	world.contents = {}
	local objects = 0
	world.services = {
		ReplicatedStorage = {
			WaitForChild = function(_self: any, name: string): any
				return node(ROOTS[name] or error(`ReplicatedStorage has no {name}`))
			end,
		},
	}
	-- Loads roblox/<...>.luau once. A module outside roblox/ is the pure port's, which Lune's own require loads.
	function world.load(path: string): any
		if loaded[path] ~= nil then
			return loaded[path]
		end
		if string.sub(path, 1, 7) ~= "roblox/" then
			return require(`../../{path}`) :: any
		end
		local folder = string.match(path, "^(.*)/") :: string
		local environment: any = {
			game = {
				GetService = function(_self: any, name: string): any
					return world.services[name] or error(`the test gives no {name}`)
				end,
			},
			workspace = world.workspace,
			print = function() end,
			warn = function(...: any)
				table.insert(world.warnings, table.concat({ ... } :: { any }, " "))
			end,
			require = function(what: any): any
				if type(what) == "table" then
					return world.load(what.path)
				end
				-- "./" is the file's folder, and an init file's "@self/" its own: the same one here.
				return world.load(`{folder}/{(string.gsub(what, "^[^/]+/", ""))}`)
			end,
			Content = {
				fromUri = roblox.Content.fromUri,
				-- An image that a test makes up isn't an Object, so its content is a uri of its own.
				fromObject = function(object: any): any
					objects += 1
					world.contents[object] = roblox.Content.fromUri(`object:{objects}`)
					return world.contents[object]
				end,
			},
		}
		for _, name in { "CFrame", "Color3", "Enum", "Instance", "UDim2", "Vector2", "Vector3" } do
			environment[name] = roblox[name]
		end
		local source = fs.readFile(`{path}.luau`)
		-- An entry script returns nothing.
		loaded[path] = luau.load(source, { debugName = path, environment = environment })() or true
		return loaded[path]
	end
	return world
end

return host
