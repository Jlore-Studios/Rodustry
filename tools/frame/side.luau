--!strict
-- Rodustry: original file (GPL-3.0).
-- One client of tools/play, loaded as a player's computer runs it: client.luau starts one, pair.luau two. `folder` is where its
-- checkout is, "" for this one or "build/before/" for another inside of it, and `given` what it gets for some of Lune's modules.
local process = require("@lune/process") :: any

local loader = require("../../bench/loader")
local calls = require("./calls")
local images = require("../play/images")
local clock = require("./clock")
local recorder = require("./recorder")
local jump = require("./jump")
local spikes = require("./spikes")
local standins = require("./standins")

export type Side = {
	-- Its modules, by their path in the checkout.
	load: (path: string) -> any,
	meter: any,
	start: () -> (),
}

local LIGHT = { "CFrame", "Color3", "Enum", "Instance", "Rect", "UDim2", "Vector2", "Vector3" }

-- `watch` sees each module of the game before anything else does. `tell` hears what Roblox is told. With `still`, the client's clock
-- stands: how many frames it takes to load, and whether a long one has a break (Breaks), then isn't up to the machine's speed.
-- `clients` is handed tests/roblox/clients, which starts the game's entry script, before anything uses it.
return function(
	kind: loader.Kind,
	folder: string,
	given: { [string]: any }?,
	watch: (file: string, module: any) -> (),
	tell: (name: string, count: number) -> (),
	still: boolean?,
	clients: ((module: any) -> ())?
): Side
	-- What was compiled is no part of the game (tools/memory/client.sh).
	loader.keeps = false
	loader.outside = clock.outside
	-- One clock for all.
	local shared: { [string]: any } = given or {}
	shared["../frame/clock"], shared["./clock"], shared["../frame/spikes"] = clock, clock, spikes
	shared["../frame/jump"] = jump
	local loadAt = loader.new(kind, function(file: string, module: any)
		local own = string.sub(file, #folder + 1)
		if string.sub(own, 1, 4) == "src/" then
			watch(own, module)
		elseif own == "tools/play/images.luau" then
			-- Packing the sprites isn't what is measured, and takes half a minute without native code.
			module.get = images.get
		elseif own == "tests/roblox/clients.luau" and clients ~= nil then
			clients(module)
		end
	end, shared)
	local function load(path: string): any
		return loadAt(folder .. path)
	end
	local meter = load("tools/frame/meter")

	local host = load("tests/roblox/host")
	local new = host.new
	function host.new(): any
		local world = new()
		world.services.Lighting = standins.Instance.new("Lighting")
		world.services.SoundService = standins.Instance.new("SoundService")
		return world
	end
	function host.run(path: string, source: string, environment: { [string]: any }): any
		local own = environment.Instance
		for _, name in LIGHT do
			environment[name] = (standins :: any)[name]
		end
		-- What the specs' own objects stand in for, a TextBox and its kind and what has an event, stays theirs.
		environment.Instance = {
			new = function(class: string): any
				return if class == "TextBox"
						or class == "TextButton"
						or class == "BindableEvent"
					then own.new(class)
					else standins.Instance.new(class)
			end,
		}
		if still then
			environment.os = setmetatable({
				clock = function(): number
					return 0
				end,
			}, { __index = os })
		end
		local moving = environment.workspace.BulkMoveTo
		if moving ~= nil and environment.workspace.light == nil then
			environment.workspace.light = true
			recorder.camera(environment.workspace)
			environment.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any }, _mode: any)
				tell("parts moved", #parts)
				if recorder.path ~= nil then
					recorder.moved(parts, frames)
				end
				if process.env.CENSUS ~= nil then
					-- The census asks where they are.
					for i, part in parts do
						part.CFrame = frames[i]
					end
				end
			end
		end
		if calls.on then
			source = calls.rewrite(path, source)
			environment[calls.NAME] = calls.counter(tell)
		end
		local names, values = {}, {}
		for name in environment do
			table.insert(names, name)
		end
		table.sort(names)
		for i, name in names do
			values[i] = environment[name]
		end
		local native = kind == "native" or (kind == "server" and string.find(source, "%-%-!native%s") ~= nil)
		local module = loader.run(`{path}.luau`, source, native, names, values)
		watch(`{path}.luau`, module)
		if path == "roblox/client/render/SpriteFrame" then
			local show = module.show
			function module.show(self: any, list: any, ...: any)
				show(self, list, ...)
				meter.pixels = (select(5, ...)) or 1
				meter.shown(self, list)
			end
		end
		return module
	end

	return {
		load = load,
		meter = meter,
		start = function()
			load("tools/play/client")
		end,
	}
end
