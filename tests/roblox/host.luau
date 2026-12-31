--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs a module of the Roblox layer under Lune: its source, with Lune's Roblox datatypes and Instances, a stand-in for
-- game's services, and a require that takes paths and Instances alike. Instances are real ones as far as Lune has them:
-- a class or a property that Roblox lacks is an error.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox: any = require("@lune/roblox")
local Time = require("../../src/core/arc/util/Time")

local host = {}

-- An event the test fires: signal:Connect(f), as Roblox's, and signal:fire(...).
function host.signal(): any
	local signal: any = { heard = {} }
	function signal.Connect(_self: any, listener: (...any) -> ()): any
		table.insert(signal.heard, listener)
		return {
			Disconnect = function()
				table.remove(signal.heard, table.find(signal.heard, listener))
			end,
		}
	end
	function signal.Wait(_self: any): ...any
		local waits = coroutine.running()
		local heard: any = nil
		heard = signal:Connect(function(...: any)
			heard:Disconnect()
			assert(coroutine.resume(waits, ...))
		end)
		return coroutine.yield()
	end
	function signal.fire(_self: any, ...: any)
		for _, listener in table.clone(signal.heard) do
			listener(...)
		end
	end
	return signal
end

-- An Instance path of the demo place (demo.project.json): WaitForChild walks it, and require takes it.
local function node(path: string): any
	return {
		path = path,
		WaitForChild = function(_self: any, name: string): any
			return node(`{path}/{name}`)
		end,
		FindFirstChild = function(_self: any, name: string): any
			local child = `{path}/{name}`
			return if fs.isFile(`{child}.luau`) or fs.isDir(child) then node(child) else nil
		end,
	}
end

local ROOTS = { RodustryShared = "roblox/shared", Rodustry = "src", RodustryServer = "roblox/server" }

-- What a test gives and sees: the services by name, workspace, what was warned, and the Content made of each object.
export type World = {
	services: { [string]: any },
	workspace: any,
	warnings: { string },
	contents: { [any]: any },
	-- What else is in ReplicatedStorage, by name.
	replicated: { [string]: any },
	-- What Roblox keeps for the player from one place to the next (TeleportService).
	kept: { [string]: any },
	-- What game has besides its services.
	game: { [string]: any },
	-- Instances that Lune lacks a part of (a TextBox has no events there): what makes the test's own, by class.
	makers: { [string]: () -> any },
	-- What DateTime.now() says, in milliseconds.
	date: number?,
	-- Roblox's task, as far as the test needs it.
	task: any,
	-- Lune's own, if the test doesn't put another clock in it.
	os: any,
	-- What the test puts in a module's place, by its path.
	modules: { [string]: any },
	load: (path: string) -> any,
}

-- Runs a module's source, which sees environment's names, and returns what it does. tools/frame puts its own here, to have
-- it compiled as Roblox does.
function host.run(path: string, source: string, environment: { [string]: any }): any
	return luau.load(source, { debugName = path, environment = environment })()
end

function host.new(): World
	local loaded: { [string]: any } = {}
	local world: any = {}
	world.warnings = {}
	world.workspace = {}
	-- As long as there is the image: what a client holds is measured with this too.
	world.contents = setmetatable({}, { __mode = "k" }) :: any
	world.makers = {}
	world.modules = {}
	world.game = {
		IsLoaded = function(): boolean
			return true
		end,
	}
	world.task = {
		wait = function() end,
		spawn = function(what: any, ...: any)
			local thread = if type(what) == "thread" then what else coroutine.create(what)
			local ok, err = coroutine.resume(thread, ...)
			if not ok then
				error(err, 0)
			end
		end,
	}
	world.os = os
	-- The entry scripts themselves, by their folder or file, for the attributes that a place's project gives them.
	world.scripts = {}
	function world.script(path: string): any
		local entry = (string.gsub(path, "/init[%.%a]*$", ""))
		world.scripts[entry] = world.scripts[entry]
			or host.attributed({ Name = entry, Parent = node(string.match(entry, "^(.*)/") or "") })
		return world.scripts[entry]
	end
	world.replicated, world.kept = {}, {}
	local objects = 0
	world.services = {
		ContentProvider = { PreloadAsync = function(_self: any, _objects: { any }) end },
		SoundService = roblox.Instance.new("SoundService"),
		-- What a client keeps from one place to the next is in world.kept.
		TeleportService = {
			GetTeleportSetting = function(_self: any, name: string): any
				return world.kept[name]
			end,
			SetTeleportSetting = function(_self: any, name: string, value: any)
				world.kept[name] = value
			end,
		},
		Lighting = roblox.Instance.new("Lighting"),
		GuiService = host.preferring(nil, {}),
		ReplicatedStorage = {
			-- Nobody asks what a start takes (roblox/shared/Marks).
			GetAttribute = function() end,
			GetAttributeChangedSignal = function(): any
				return host.signal()
			end,
			WaitForChild = function(_self: any, name: string): any
				if world.replicated[name] ~= nil then
					return world.replicated[name]
				end
				return node(ROOTS[name] or error(`ReplicatedStorage has no {name}`))
			end,
			FindFirstChild = function(_self: any, name: string): any
				return world.replicated[name]
			end,
		},
		ServerScriptService = {
			WaitForChild = function(_self: any, name: string): any
				return node(ROOTS[name] or error(`ServerScriptService has no {name}`))
			end,
		},
	}
	function world.game.IsLoaded(): boolean
		return true
	end
	function world.game.GetService(_self: any, name: string): any
		return world.services[name] or error(`the test gives no {name}`)
	end
	-- Loads roblox/<...>.luau once, or a folder's init. A module outside roblox/ is the pure port's, which Lune's own require loads.
	function world.load(path: string): any
		if world.modules[path] ~= nil then
			return world.modules[path]
		elseif loaded[path] ~= nil then
			return loaded[path]
		end
		if string.sub(path, 1, 7) ~= "roblox/" then
			return require(`../../{path}`) :: any
		elseif not fs.isFile(`{path}.luau`) then
			return world.load(`{path}/init`)
		end
		local folder = string.match(path, "^(.*)/") :: string
		local environment: any = {
			game = world.game,
			script = world.script(path),
			workspace = world.workspace,
			task = world.task,
			-- The date the game has, unless a test says another.
			DateTime = {
				now = function(): any
					return { UnixTimestampMillis = world.date or Time.millis() }
				end,
			},
			os = world.os,
			-- Luau's own, unless a test has one that doesn't catch all.
			xpcall = world.xpcall or xpcall,
			print = world.print or function() end,
			warn = function(...: any)
				table.insert(world.warnings, table.concat({ ... } :: { any }, " "))
			end,
			require = function(what: any): any
				if type(what) == "table" then
					-- A module the test makes up has its value.
					return if what.value ~= nil then what.value else world.load(what.path)
				end
				if string.sub(what, 1, 3) == "../" then
					return world.load(`{string.match(folder, "^(.*)/")}/{string.sub(what, 4)}`)
				end
				-- "./" is the file's folder, and an init file's "@self/" its own: the same one here.
				return world.load(`{folder}/{(string.gsub(what, "^[^/]+/", ""))}`)
			end,
			-- As random as a test wants it.
			Random = {
				new = function(): any
					return {
						NextInteger = function(_self: any, least: number, _most: number): number
							return least
						end,
					}
				end,
			},
			Content = {
				fromUri = roblox.Content.fromUri,
				none = (roblox.Content :: any).none,
				-- An image that a test makes up isn't an Object, so its content is a uri of its own.
				fromObject = function(object: any): any
					if world.contents[object] == nil then
						objects += 1
						world.contents[object] = roblox.Content.fromUri(`object:{objects}`)
					end
					return world.contents[object]
				end,
			},
		}
		for _, name in
			{
				"CFrame",
				"Color3",
				"ColorSequence",
				"Enum",
				"Instance",
				"NumberRange",
				"NumberSequence",
				"Rect",
				"UDim",
				"UDim2",
				"Vector2",
				"Vector3",
			}
		do
			environment[name] = roblox[name]
		end
		environment.Instance = {
			new = function(class: string): any
				local maker = world.makers[class]
				return if maker ~= nil then maker() else roblox.Instance.new(class)
			end,
		}
		-- Lune has none.
		environment.TweenInfo = {
			new = function(seconds: number, style: any): any
				return { Time = seconds, EasingStyle = style }
			end,
		}
		local source = fs.readFile(`{path}.luau`)
		-- An entry script returns nothing.
		loaded[path] = host.run(path, source, environment) or true
		return loaded[path]
	end
	return world
end

-- Gives a GuiService's stand-in the size of texts that the player has chosen, "Medium" if nil. Setting its PreferredTextSize tells
-- those who listen, and so does setting its SelectedObject.
function host.preferring(name: string?, service: any): any
	local changed = { PreferredTextSize = host.signal(), SelectedObject = host.signal() }
	local values: { [string]: any } = { PreferredTextSize = { Name = name or "Medium" } }
	function service.GetPropertyChangedSignal(_self: any, property: string): any
		return changed[property] or error(`the test's GuiService doesn't tell of {property}`)
	end
	return setmetatable(service, {
		__index = function(_self: any, field: string): any
			return values[field]
		end,
		__newindex = function(self: any, field: string, value: any)
			if changed[field] == nil then
				rawset(self, field, value)
				return
			end
			values[field] = value
			changed[field]:fire()
		end,
	})
end

-- Gives an Instance's stand-in its children, which node's become.
local function parented(instance: any): any
	local children: { any } = {}
	instance.children = children
	function instance.GetChildren(_self: any): { any }
		return table.clone(children)
	end
	function instance.FindFirstChild(_self: any, name: string): any
		for _, child in children do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	return instance
end

-- A Folder's or a value's stand-in, for a parent that is one itself, as a Player is.
function host.child(class: string): any
	local parent: any = nil
	local self: any
	local fields: any = parented({ ClassName = class, Name = class })
	function fields.IsA(_self: any, of: string): boolean
		return of == class or (of == "ValueBase" and string.find(class, "Value$") ~= nil)
	end
	function fields.Destroy()
		self.Parent = nil
	end
	self = setmetatable({}, {
		__index = function(_self: any, field: string): any
			return if field == "Parent" then parent else fields[field]
		end,
		__newindex = function(_self: any, field: string, value: any)
			if field ~= "Parent" then
				fields[field] = value
				return
			end
			if parent ~= nil then
				table.remove(parent.children, table.find(parent.children, self))
			end
			parent = value
			if value ~= nil then
				table.insert(value.children, self)
			end
		end,
	})
	return self
end

-- Has a world make such ones for what a player's stats are.
function host.makesValues(world: any)
	for _, class in { "Folder", "IntValue", "NumberValue", "StringValue" } do
		world.makers[class] = function(): any
			return host.child(class)
		end
	end
end

-- Gives an Instance's stand-in its attributes, and children.
function host.attributed(instance: any): any
	parented(instance)
	local attributes: { [string]: any } = {}
	function instance.GetAttribute(_self: any, name: string): any
		return attributes[name]
	end
	local changed: { [string]: any } = {}
	function instance.SetAttribute(_self: any, name: string, value: any)
		local before = attributes[name]
		attributes[name] = value
		if changed[name] ~= nil and before ~= value then
			changed[name]:fire()
		end
	end
	function instance.GetAttributeChangedSignal(_self: any, name: string): any
		changed[name] = changed[name] or host.signal()
		return changed[name]
	end
	return instance
end

-- What the server says of itself, a StringValue with an attribute.
function host.about(): any
	return host.attributed({ Value = "" })
end

return host
