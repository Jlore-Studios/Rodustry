--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.assets against Java's results in data/upstream/vectors/assets.json: scripts of an AssetManager whose loaders depend
-- on each other's assets and fail at every step, with an executor that runs a task where it's submitted, as the port's
-- does. Then the port's own: the default loaders, bundles, and a Loadable's name.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local AssetDescriptor = require("../../../../src/core/arc/assets/AssetDescriptor")
local AssetLoader = require("../../../../src/core/arc/assets/loaders/AssetLoader")
local AssetLoaderParameters = require("../../../../src/core/arc/assets/AssetLoaderParameters")
local AssetManager = require("../../../../src/core/arc/assets/AssetManager")
local AsynchronousAssetLoader = require("../../../../src/core/arc/assets/loaders/AsynchronousAssetLoader")
local Class = require("../../../../src/core/java/Class")
local Core = require("../../../../src/core/arc/Core")
local Fi = require("../../../../src/core/arc/files/Fi")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local I18NBundleLoader = require("../../../../src/core/arc/assets/loaders/I18NBundleLoader")
local Loadable = require("../../../../src/core/arc/assets/Loadable")
local Locale = require("../../../../src/core/java/Locale")
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local Obj = require("../../../../src/core/java/Obj")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Sound = require("../../../../src/core/arc/audio/Sound")
local SynchronousAssetLoader = require("../../../../src/core/arc/assets/loaders/SynchronousAssetLoader")
local TextureRegion = require("../../../../src/core/arc/graphics/g2d/TextureRegion")
local Throwable = require("../../../../src/core/java/Throwable")

local vectors = json.decode(fs.readFile("data/upstream/vectors/assets.json"))

local scratch = buffer.create(4)
local function bits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readu32(scratch, 0)
end

local log: { string } = {}
local function note(text: string)
	table.insert(log, text .. ";")
end

-- The vectors' asset classes, by their index in assetTypes.
local types: { any } = {}
for i, name in { "AssetA", "AssetB", "AssetC", "AssetD", "AssetR", "AssetL" } do
	local class: any = if name == "AssetL" then setmetatable({}, Loadable) else {}
	class.__index = class
	class.toString = function(self: any): string
		return self.name
	end
	if i <= 2 then
		class.dispose = function(self: any)
			note("dispose " .. self.name)
		end
	end
	Class.define(class, { name = "rodustry.VectorsArc$" .. name, kind = "class" })
	types[i] = class
end
local AssetR, AssetL = types[5], types[6]

local function make(type_: number, name: string): any
	return setmetatable({ name = name }, types[type_ + 1])
end

local function causes(e: any): string
	local out: { string } = {}
	local at: Throwable.Throwable? = Throwable.of(e)
	while at ~= nil do
		table.insert(out, Throwable.toString(at))
		at = at.cause
	end
	return table.concat(out, " < ")
end

type Script = { manager: any, deps: { [string]: any }, fails: { [string]: number } }

local function newScript(data: any): Script
	local script: Script = {
		manager = AssetManager.new(function(name: string): any
			note("resolve " .. name)
			return Fi.new(name)
		end, false),
		deps = {},
		fails = {},
	}
	for _, entry in data.deps do
		script.deps[entry[1]] = entry[2]
	end
	for _, entry in data.fails do
		script.fails[entry[1]] = entry[2]
	end
	return script
end

local function fail(script: Script, name: string, step: number)
	if script.fails[name] == step then
		error(`ArcRuntimeException: fail {step} {name}`, 0)
	end
end

local function dependencies(script: Script, name: string): any
	note("deps " .. name)
	fail(script, name, 0)
	local list = script.deps[name]
	if list == nil then
		return nil
	end
	local out = Seq.new(#list % 2 == 0, 2)
	for _, dep in list do
		out:add(AssetDescriptor.new(dep[1], types[dep[2] + 1]))
	end
	return out
end

local function loader(script: Script, class: any, type_: number, tag: string): any
	local self: any = setmetatable({}, class)
	AssetLoader.construct(self, script.manager:getFileHandleResolver())
	function self.getDependencies(_: any, fileName: string, _file: any, _parameter: any): any
		return dependencies(script, fileName)
	end
	function self.load(_: any, _m: any, fileName: string, file: any, _parameter: any): any
		note(`{tag} load {fileName} {file:path()}`)
		fail(script, fileName, 1)
		return make(type_, fileName)
	end
	function self.loadAsync(_: any, _m: any, fileName: string, file: any, _parameter: any)
		note(`{tag} async {fileName} {file:path()}`)
		fail(script, fileName, 1)
	end
	function self.loadSync(_: any, _m: any, fileName: string, _file: any, _parameter: any): any
		note(`{tag} sync {fileName}`)
		fail(script, fileName, 2)
		return make(type_, fileName)
	end
	return self
end

local function hook(desc: any, errored: boolean): string
	desc.loaded = function(t: any)
		note("loaded " .. (if type(t.name) == "string" then t.name else "loader"))
	end
	if errored then
		desc.errored = function(t: any)
			note("errored " .. causes(t))
		end
	end
	return desc:toString()
end

local function show(asset: any): string
	return if asset == nil then "null" elseif type(asset.name) == "string" then asset.name else "loader"
end

local function showAll(out: any, f: (any) -> string): string
	local parts = {}
	for i, x in out do
		parts[i + 1] = f(x)
	end
	return "[" .. table.concat(parts, ", ") .. "]"
end

type Op = (s: Script, name: string, t: any, n: number, type_: number, loadable: any) -> any
local ops: { [string]: Op } = {
	load = function(s, name, t, n)
		return hook(s.manager:load(name, t), n == 1)
	end,
	loadParams = function(s, name, t, n)
		local parameters = AssetLoaderParameters.new(function(am: any, file: string, c: any)
			note(`callback {file} {AssetDescriptor.classOf(c):getSimpleName()} {am == s.manager}`)
		end)
		return hook(s.manager:load(name, t, parameters), n == 1)
	end,
	loadDesc = function(s, name, t, n)
		return hook(s.manager:load(AssetDescriptor.new(Fi.new(name), t)), n == 1)
	end,
	loadable = function(s, _name, _t, n, _type, loadable)
		return hook(s.manager:load(loadable), n == 1)
	end,
	loadRun = function(s, name, _t, n)
		return hook(
			s.manager:loadRun(name, AssetR, function()
				note("run async")
			end, function()
				note("run sync")
			end),
			n == 1
		)
	end,
	update = function(s)
		return s.manager:update()
	end,
	finish = function(s)
		return s.manager:finishLoading()
	end,
	finishAsset = function(s, name)
		return s.manager:finishLoadingAsset(name)
	end,
	unload = function(s, name)
		return s.manager:unload(name)
	end,
	contains = function(s, name)
		return s.manager:contains(name)
	end,
	containsType = function(s, name, t)
		return s.manager:contains(name, t)
	end,
	isLoaded = function(s, name)
		return s.manager:isLoaded(name)
	end,
	isLoadedType = function(s, name, t)
		return s.manager:isLoaded(name, t)
	end,
	get = function(s, name)
		return show(s.manager:get(name))
	end,
	getType = function(s, name, t)
		return show(s.manager:get(name, t))
	end,
	getOrNull = function(s, name, t)
		return show(s.manager:getOrNull(name, t))
	end,
	getAll = function(s, _name, t)
		return showAll(s.manager:getAll(t, Seq.new()), show)
	end,
	entries = function(s, _name, t)
		return showAll(s.manager:getAllEntries(t, Seq.new()), function(e: any): string
			return e.key .. "=" .. show(e.value)
		end)
	end,
	fileNameOf = function(s, name, t)
		local asset = s.manager:getOrNull(name, t)
		return if asset == nil then nil else `{s.manager:getAssetFileName(asset)} {s.manager:containsAsset(asset)}`
	end,
	getLoader = function(s, name, t)
		local found = s.manager:getLoader(t, name)
		return if found == nil then "none" elseif found == s.manager:getLoader(t) then "default" else "suffix"
	end,
	refs = function(s, name)
		return s.manager:getReferenceCount(name)
	end,
	setRefs = function(s, name, _t, n)
		return s.manager:setReferenceCount(name, n)
	end,
	dependencies = function(s, name)
		local list = s.manager:getDependencies(name)
		return if list == nil then "null" else Obj.toString(list)
	end,
	assetType = function(s, name)
		local t = s.manager:getAssetType(name)
		return if t == nil then nil else AssetDescriptor.classOf(t):getSimpleName()
	end,
	add = function(s, name, t, _n, type_)
		return s.manager:addAsset(name, t, make(type_, "added " .. name))
	end,
	listener = function(s, _name, _t, n)
		s.manager:setErrorListener(if n == 1
			then function(d: any, e: any)
				note(`listener {d:toString()} {causes(e)}`)
			end
			else nil)
	end,
	clear = function(s)
		return s.manager:clear()
	end,
	dispose = function(s)
		return s.manager:dispose()
	end,
}

-- What Java calls an asset that is its own loader isn't the port's name for it.
local function plain(text: any): any
	return if type(text) == "string"
		then (string
			.gsub(text, "rodustry%.VectorsArc%$AssetScript[%w%$@]*", "loader")
			:gsub("arc%.assets%.AssetManager%$[%w@]*", "loader"))
		else text
end

local function withFiles(run: () -> ())
	local core = Core :: any
	local files, audio = core.files, core.audio
	core.files = MockFiles.new()
	local ok, e = pcall(run)
	core.files, core.audio = files, audio
	if not ok then
		error(e, 0)
	end
end

local tests: { [string]: () -> () } = {}

tests["an AssetManager loads, counts and unloads as Java's does"] = function()
	withFiles(function()
		for i, data in vectors.scripts do
			local s = newScript(data)
			local loadable = setmetatable({
				name = "loadable",
				loadAsync = function(_: any)
					note("loadable async")
					fail(s, "AssetL", 1)
				end,
				loadSync = function(_: any)
					note("loadable sync")
					fail(s, "AssetL", 2)
				end,
				getDependencies = function(_: any): any
					return dependencies(s, "AssetL")
				end,
			}, AssetL)
			local m = s.manager
			m:setLoader(types[1], loader(s, SynchronousAssetLoader, 0, "A"))
			m:setLoader(types[2], loader(s, AsynchronousAssetLoader, 1, "B"))
			m:setLoader(types[3], ".x", loader(s, AsynchronousAssetLoader, 2, "Cx"))
			m:setLoader(types[3], nil, loader(s, SynchronousAssetLoader, 2, "C"))
			m:setLoader(types[3], ".y.x", loader(s, SynchronousAssetLoader, 2, "Cyx"))
			for j, op in data.ops do
				local at = `script {i}, op {j}, {op[1]} {op[2]} {op[3]} {op[4]}`
				log = {}
				local ok, out = pcall(ops[op[1]], s, op[2], types[op[3] + 1], op[4], op[3], loadable)
				if not ok then
					assert.equal(out ~= nil and causes(out), type(op[5]) == "table" and op[5].error, at)
				else
					assert.equal(if out == nil then json.null else out, plain(op[5]), at)
				end
				assert.equal(table.concat(log), plain(op[6]), at .. ": log")
				assert.equal(m:getDiagnostics() .. Obj.toString(m:getAssetNames()), op[7], at .. ": diagnostics")
				assert.equal(m:getLoadedAssets(), op[8], at .. ": loaded")
				assert.equal(m:getQueuedAssets(), op[9], at .. ": queued")
				assert.equal(bits(m:getProgress()), op[10], at .. ": progress")
				assert.equal(m:isFinished(), op[11], at .. ": finished")
				local current = m:getCurrentLoading()
				assert.equal(if current == nil then json.null else current:toString(), op[12], at .. ": current")
			end
		end
	end)
end

tests["a resolver is a function or an object with resolve"] = function()
	local tree = {
		resolve = function(_self: any, name: string): any
			return "tree " .. name
		end,
	}
	local self: any = setmetatable({}, SynchronousAssetLoader)
	AssetLoader.construct(self, tree)
	assert.equal(self:resolve("a"), "tree a")
	AssetLoader.construct(self, function(name: string): any
		return "function " .. name
	end)
	assert.equal(self:resolve("a"), "function a")
	assert.equal(AssetManager.new(tree):getFileHandleResolver(), tree)
end

tests["a loadable's name is its class's"] = function()
	assert.equal(Loadable.getName(setmetatable({}, AssetL)), "AssetL")
	assert.equal(Loadable.getDependencies(setmetatable({}, AssetL)), nil)
	assert.equal(AssetDescriptor.new(Sound).fileName, "Sound")
	assert.equal(AssetDescriptor.new("a\\b", Sound):toString(), "a/b, arc.audio.Sound")
	local ok, e = pcall(AssetDescriptor.new, {})
	assert.equal(ok, false)
	assert.equal(string.find(tostring(e), "Class.define", 1, true) ~= nil, true)
end

tests["update for a time loads everything, and an asset nothing loads isn't waited for"] = function()
	withFiles(function()
		local s = newScript({ deps = {}, fails = {} })
		s.manager:setLoader(types[2], loader(s, AsynchronousAssetLoader, 1, "B"))
		s.manager:load("a", types[2])
		s.manager:load("b", types[2])
		assert.equal(s.manager:update(5), true)
		assert.equal(s.manager:getLoadedAssets(), 2)
		s.manager:load("c", types[2])
		s.manager:finishLoadingAsset(AssetDescriptor.new("c", types[2]))
		assert.equal(s.manager:isLoaded(AssetDescriptor.new("c", types[2])), true)
		assert.equal(show(s.manager:get(AssetDescriptor.new("c", types[2]))), "c")
		local ok, e = pcall(s.manager.finishLoadingAsset, s.manager, "never")
		assert.equal(ok, false)
		assert.equal(string.find(tostring(e), "nothing is loading never", 1, true) ~= nil, true)
	end)
end

tests["an asset's dependencies are each kept once, by name and type, in order"] = function()
	withFiles(function()
		local s = newScript({ deps = {}, fails = {} })
		local list = Seq.new(false, 4)
		for _, dep in { { "a", 1 }, { "b", 1 }, { "b", 1 }, { "a", 2 }, { "a", 1 }, { "c", 1 } } do
			list:add(AssetDescriptor.new(dep[1] :: string, types[dep[2] :: number]))
		end
		local parent = loader(s, SynchronousAssetLoader, 2, "C")
		function parent.getDependencies(_: any, _fileName: string, _file: any, _parameter: any): any
			return list
		end
		s.manager:setLoader(types[1], loader(s, SynchronousAssetLoader, 0, "A"))
		s.manager:setLoader(types[2], loader(s, SynchronousAssetLoader, 1, "B"))
		s.manager:setLoader(types[3], parent)
		s.manager:load("parent", types[3])
		s.manager:finishLoading()
		local names = showAll(list, function(desc: any): string
			return desc.fileName .. (table.find(types, desc.type) :: number)
		end)
		assert.equal(names, "[a1, b1, a2, c1]")
		assert.equal(list.ordered, false)
		assert.equal(Obj.toString(s.manager:getDependencies("parent")), "[a, b, c]")
	end)
end

tests["unloading an asset leaves a dependency that is queued again in the queue"] = function()
	withFiles(function()
		local s = newScript({ deps = { { "parent", { { "child", 0 } } } }, fails = {} })
		s.manager:setLoader(types[1], loader(s, SynchronousAssetLoader, 0, "A"))
		s.manager:load("parent", types[1])
		s.manager:finishLoading()
		s.manager:unload("child")
		s.manager:load("child", types[1])
		s.manager:unload("parent")
		assert.equal(s.manager:contains("child"), true)
		assert.equal(s.manager:getQueuedAssets(), 1)
	end)
end

tests["a manager whose taskFailed keeps the error to itself goes on without the asset"] = function()
	withFiles(function()
		local s = newScript({ deps = {}, fails = { { "bad", 1 } } })
		s.manager:setLoader(types[1], loader(s, SynchronousAssetLoader, 0, "A"))
		local failed = {}
		function s.manager.taskFailed(_self: any, desc: any, ex: any)
			table.insert(failed, `{desc.fileName}: {ex}`)
		end
		s.manager:load("bad", types[1])
		s.manager:load("good", types[1])
		s.manager:finishLoading()
		assert.equal(table.concat(failed, "; "), "bad: ArcRuntimeException: fail 1 bad")
		assert.equal(Obj.toString(s.manager:getAssetNames()), "[good]")
	end)
end

tests["a cleared manager loads again, and a disposed one can't"] = function()
	withFiles(function()
		local s = newScript({ deps = {}, fails = {} })
		s.manager:setLoader(types[2], loader(s, AsynchronousAssetLoader, 1, "B"))
		s.manager:load("a", types[2])
		s.manager:finishLoading()
		local asset = s.manager:get("a")
		s.manager:clear()
		assert.equal(s.manager:getAssetFileName(asset), nil)
		s.manager:load("a", types[2])
		s.manager:finishLoading()
		assert.equal(s.manager:getAssetFileName(s.manager:get("a")), "a")
		s.manager:dispose()
		s.manager:load("a", types[2])
		local ok, e = pcall(s.manager.finishLoading, s.manager)
		assert.equal(ok, false)
		assert.equal(string.find(causes(e), "RejectedExecutionException", 1, true) ~= nil, true)
	end)
end

tests["the default loaders load bundles, and a type without one errors"] = function()
	withFiles(function()
		local folder = Fi.tempDirectory("bundles")
		folder:child("bundle.properties"):writeString("name = root\nother = {0}!")
		folder:child("bundle_fr.properties"):writeString("name = français")
		local m = AssetManager.new(function(name: string): any
			return folder:child(name)
		end)
		local before = Locale.getDefault()
		Locale.setDefault(Locale.new("fr"))
		m:load("bundle", I18NBundle)
		m:finishLoading()
		Locale.setDefault(before)
		local bundle = m:get("bundle", I18NBundle)
		assert.equal(bundle:get("name"), "français")
		assert.equal(bundle:format("other", { "a" }), "a!")
		m:unload("bundle")

		m:load("bundle", I18NBundle, I18NBundleLoader.I18NBundleParameter.new(Locale.new("fr"), "ISO-8859-1"))
		m:finishLoading()
		assert.equal(m:get("bundle"):get("name"), "franÃ§ais")
		folder:deleteDirectory()

		local ok, e = pcall(m.load, m, "a.png", TextureRegion)
		assert.equal(ok, false)
		assert.equal(e, "ArcRuntimeException: No loader for type: TextureRegion")
	end)
end

return tests
