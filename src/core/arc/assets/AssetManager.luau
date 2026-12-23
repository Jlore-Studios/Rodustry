--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/AssetManager.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a Java class is a class table.

-- Loads and stores assets like textures, bitmapfonts, tile maps, sounds, music and so on.
-- @author mzechner
--
-- The translation:
-- - An asset's type is its class table: manager:get("a.ogg", Sound). AssetDescriptor's header says how one gets a name.
-- - load, get, contains, isLoaded and finishLoadingAsset tell their overloads apart by their arguments: a file name
--   (then a type and parameters), an AssetDescriptor, or, for load, a Loadable.
-- - The error an AssetErrorListener or a descriptor's errored gets is a Throwable (src/core/java/Throwable.luau), and so
--   is the ArcRuntimeException that update() throws. An AssetErrorListener is a function: (asset, throwable) -> ().
-- - There is one thread, so nothing is synchronized, and update(millis), whose clock is the simulation's, loads all it
--   can. A host that spreads loading over frames calls update().
-- - Java's finishLoadingAsset waits forever for an asset that nothing is loading. This one errors.
-- - Shader and Cubemap are OpenGL's (docs/PLAN.md: gl-rendering), so they have no default loader, and loading one errors
--   "No loader for type" unless a host sets its own with setLoader.
local AssetDescriptor = require("./AssetDescriptor")
local AssetLoadingTask = require("./AssetLoadingTask")
local AssetLoader = require("./loaders/AssetLoader")
local AsynchronousAssetLoader = require("./loaders/AsynchronousAssetLoader")
local Core = require("../Core")
local CustomLoader = require("./loaders/CustomLoader")
local Disposable = require("../util/Disposable")
local Font = require("../graphics/g2d/Font")
local FontLoader = require("./loaders/FontLoader")
local I18NBundle = require("../util/I18NBundle")
local I18NBundleLoader = require("./loaders/I18NBundleLoader")
local Music = require("../audio/Music")
local MusicLoader = require("./loaders/MusicLoader")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectIntMap = require("../struct/ObjectIntMap")
local ObjectMap = require("../struct/ObjectMap")
local ObjectSet = require("../struct/ObjectSet")
local Pixmap = require("../graphics/Pixmap")
local PixmapLoader = require("./loaders/PixmapLoader")
local Seq = require("../struct/Seq")
local Sound = require("../audio/Sound")
local SoundLoader = require("./loaders/SoundLoader")
local Texture = require("../graphics/Texture")
local TextureAtlas = require("../graphics/g2d/TextureAtlas")
local TextureAtlasLoader = require("./loaders/TextureAtlasLoader")
local TextureLoader = require("./loaders/TextureLoader")
local Threads = require("../util/Threads")
local Throwable = require("../../java/Throwable")
local Time = require("../util/Time")

type AssetDescriptor = AssetDescriptor.AssetDescriptor

local f32 = Num.f32

local AssetManager = {}
AssetManager.__index = AssetManager
AssetManager.isDisposed = Disposable.isDisposed

export type AssetErrorListener = (asset: AssetDescriptor, throwable: any) -> ()
export type AssetManager = any

local function raise(className: string, message: string): never
	error(`{className}: {message}`, 0)
end

local function simpleName(type_: any): string
	return AssetDescriptor.classOf(type_):getSimpleName()
end

-- this.assets.get(type), whose ObjectMap refuses a null type: that of an asset that's gone.
local function ofType(self: any, type_: any): any
	if type_ == nil then
		raise("IllegalArgumentException", "key cannot be null.")
	end
	return self.assets[type_]
end

local function internal(): (string) -> any
	local files = Core.files
	return function(fileName: string): any
		return files:internal(fileName)
	end
end

function AssetManager.construct(self: AssetManager, resolver: AssetLoader.FileHandleResolver?, defaultLoaders: boolean?)
	-- Java's maps by class. byType is the order their classes were added in, where Java's is arbitrary.
	self.assets = {} :: { [any]: any }
	self.byType = {} :: { any }
	self.loaders = {} :: { [any]: any }
	self.assetTypes = ObjectMap.new()
	self.assetDependencies = ObjectMap.new()
	self.injected = ObjectSet.new()
	self.loadQueue = Seq.new()
	self.tasks = Seq.new()
	self.resolver = resolver or internal()
	self.listener = nil
	self.loaded = 0
	self.toLoad = 0
	self.peakTasks = 0
	if defaultLoaders ~= false then
		self:setLoader(Font, FontLoader.new(self.resolver))
		self:setLoader(Music, MusicLoader.new(self.resolver))
		self:setLoader(Pixmap, PixmapLoader.new(self.resolver))
		self:setLoader(Sound, SoundLoader.new(self.resolver))
		self:setLoader(TextureAtlas, TextureAtlasLoader.new(self.resolver))
		self:setLoader(Texture, TextureLoader.new(self.resolver))
		self:setLoader(I18NBundle, I18NBundleLoader.new(self.resolver))
	end
	self.executor = Threads.executor("Assets", 1)
end

-- Creates a new AssetManager, by default with a resolver of internal files, and all default loaders. If you don't add the
-- default loaders then you do have to manually add the loaders you need, including any loaders they might depend on.
function AssetManager.new(resolver: AssetLoader.FileHandleResolver?, defaultLoaders: boolean?): AssetManager
	local self: any = setmetatable({}, AssetManager)
	AssetManager.construct(self, resolver, defaultLoaders)
	return self
end

-- Returns the FileHandleResolver for which this AssetManager was loaded with.
function AssetManager.getFileHandleResolver(self: AssetManager): AssetLoader.FileHandleResolver
	return self.resolver
end

-- The asset with this name, and type if one is given, or of this descriptor. Errors if it isn't loaded.
function AssetManager.get(self: AssetManager, a: string | AssetDescriptor, type_: any?): any
	if type(a) ~= "string" then
		return self:get(a.fileName, a.type)
	end
	local asset = self:getOrNull(a, if type_ == nil then self.assetTypes:get(a) else type_)
	if asset == nil then
		raise("ArcRuntimeException", "Asset not loaded: " .. a)
	end
	return asset
end

-- The asset, or nil if not found.
function AssetManager.getOrNull(self: AssetManager, fileName: string, type_: any): any
	local assetsByType = if type_ == nil then nil else self.assets[type_]
	if assetsByType == nil then
		return nil
	end
	local assetContainer = assetsByType:get(fileName)
	if assetContainer == nil then
		return nil
	end
	return assetContainer.object
end

-- Adds all the assets matching the specified type to out, and returns it.
function AssetManager.getAll(self: AssetManager, type_: any, out: any): any
	local assetsByType = self.assets[type_]
	if assetsByType ~= nil then
		for _, asset in assetsByType:entries() do
			out:add(asset.value.object)
		end
	end
	return out
end

-- Adds all the assets matching the specified type to out, as entries by file name, and returns it.
function AssetManager.getAllEntries(self: AssetManager, type_: any, out: any): any
	local assetsByType = self.assets[type_]
	if assetsByType ~= nil then
		for _, asset in assetsByType:entries() do
			local entry = ObjectMap.Entry.new()
			entry.key = asset.key
			entry.value = asset.value.object
			out:add(entry)
		end
	end
	return out
end

-- Returns true if an asset with the specified name, and type if one is given, is loading, queued to be loaded, or has been
-- loaded.
function AssetManager.contains(self: AssetManager, fileName: string, type_: any?): boolean
	local function is(assetDesc: AssetDescriptor): boolean
		return (type_ == nil or assetDesc.type == type_) and assetDesc.fileName == fileName
	end
	if self.tasks.size > 0 and is(self.tasks:first().assetDesc) then
		return true
	end
	for i = 0, self.loadQueue.size - 1 do
		if is(self.loadQueue:get(i)) then
			return true
		end
	end
	return self:isLoaded(fileName, type_)
end

-- Removes the asset and all its dependencies, if they are not used by other assets.
function AssetManager.unload(self: AssetManager, fileName: string)
	-- check if it's currently processed (and the first element in the stack, thus not a dependency) and cancel if necessary
	if self.tasks.size > 0 then
		local currAsset = self.tasks:first()
		if currAsset.assetDesc.fileName == fileName then
			currAsset.cancel = true
			return
		end
	end

	-- check if it's in the queue
	for i = 0, self.loadQueue.size - 1 do
		if self.loadQueue:get(i).fileName == fileName then
			self.toLoad -= 1
			self.loadQueue:removeInt(i)
			return
		end
	end

	-- get the asset and its type
	local type_ = self.assetTypes:get(fileName)
	if type_ == nil then
		return
	end

	local assetRef = self.assets[type_]:get(fileName)
	if assetRef == nil then
		return
	end

	-- if it is reference counted, decrement ref count and check if we can really get rid of it.
	assetRef.count -= 1
	if assetRef.count <= 0 then
		-- if it is disposable dispose it
		local object = assetRef.object
		if type(object) == "table" and type(object.dispose) == "function" then
			object:dispose()
		end

		-- remove the asset from the manager.
		self.assetTypes:remove(fileName)
		self.assets[type_]:remove(fileName)
	end

	-- remove any dependencies (or just decrement their ref count).
	local dependencies = self.assetDependencies:get(fileName)
	if dependencies ~= nil then
		for _, dependency in dependencies do
			if self:isLoaded(dependency) then
				self:unload(dependency)
			end
		end
	end
	-- remove dependencies if ref count < 0
	if assetRef.count <= 0 then
		self.assetDependencies:remove(fileName)
	end
end

local function nameIn(assetsByType: any, asset: any): string?
	for _, fileName in assetsByType:keys() do
		if Obj.equals(asset, assetsByType:get(fileName).object) then
			return fileName
		end
	end
	return nil
end

-- Whether the asset is contained in this manager, under its own class.
function AssetManager.containsAsset(self: AssetManager, asset: any): boolean
	local assetsByType = self.assets[getmetatable(asset)]
	return assetsByType ~= nil and nameIn(assetsByType, asset) ~= nil
end

-- The filename of the asset or nil.
function AssetManager.getAssetFileName(self: AssetManager, asset: any): string?
	for _, assetType in self.byType do
		local fileName = nameIn(self.assets[assetType], asset)
		if fileName ~= nil then
			return fileName
		end
	end
	return nil
end

-- Whether an AssetDescriptor's asset, or the one with this file name, and type if one is given, is loaded.
function AssetManager.isLoaded(self: AssetManager, a: (string | AssetDescriptor)?, type_: any?): boolean
	if a == nil then
		return false
	elseif type(a) ~= "string" then
		return self:isLoaded(a.fileName)
	elseif type_ == nil then
		return self.assetTypes:containsKey(a)
	end
	return self:getOrNull(a, type_) ~= nil
end

-- Returns the loader for the given type and the specified filename. If no loader exists for the specific filename, the
-- default loader for that type is returned, as it is without a filename. Nil if none exists.
function AssetManager.getLoader(self: AssetManager, type_: any, fileName: string?): any
	local loaders = self.loaders[type_]
	if loaders == nil or loaders.size < 1 then
		return nil
	end
	if fileName == nil then
		return loaders:get("")
	end
	local result = nil
	local l = -1
	for _, entry in loaders:entries() do
		-- endsWith: string.sub(s, -0) is all of s
		if #entry.key > l and (entry.key == "" or string.sub(fileName, -#entry.key) == entry.key) then
			result = entry.value
			l = #entry.key
		end
	end
	return result
end

-- Loads a custom one-time 'asset' that knows how to load itself.
function AssetManager.loadRun(
	self: AssetManager,
	name: string,
	type_: any,
	loadasync: () -> (),
	loadsync: (() -> ())?
): AssetDescriptor
	if self:getLoader(type_) == nil then
		local loader = CustomLoader.new()
		function loader.loadAsync(_self: any, _manager: any, _fileName: string, _file: any, _parameter: any)
			loadasync()
		end
		function loader.loadSync(this: any, manager: any, fileName: string, file: any, parameter: any): any
			if loadsync ~= nil then
				loadsync()
			end
			return CustomLoader.loadSync(this, manager, fileName, file, parameter)
		end
		self:setLoader(type_, loader)
	else
		raise(
			"IllegalArgumentException",
			"Class already registered or loaded: class " .. AssetDescriptor.classOf(type_):getName()
		)
	end
	return self:load(name, type_, nil)
end

local function loadLoadable(self: AssetManager, load: any): AssetDescriptor
	local class: any = getmetatable(load)
	if self:getLoader(class) == nil then
		local loader: any = setmetatable({}, AsynchronousAssetLoader)
		AssetLoader.construct(loader, internal())
		function loader.loadAsync(_self: any, _manager: any, _fileName: string, _file: any, _parameter: any)
			load:loadAsync()
		end
		function loader.loadSync(_self: any, _manager: any, _fileName: string, _file: any, _parameter: any): any
			load:loadSync()
			return load
		end
		function loader.getDependencies(_self: any, _fileName: string, _file: any, _parameter: any): any
			return load:getDependencies()
		end
		self:setLoader(class, loader)
	end
	return self:load(load:getName(), class, nil)
end

-- Adds the given asset to the loading queue of the AssetManager: load(fileName, type, parameter?), whose file name's
-- interpretation depends on the AssetLoader, load(descriptor), or load(loadable), a custom one-time 'asset' that knows how
-- to load itself.
function AssetManager.load(
	self: AssetManager,
	a: string | AssetDescriptor | any,
	type_: any?,
	parameter: any?
): AssetDescriptor
	if AssetDescriptor.instanceOf(a) then
		return self:load(a.fileName, a.type, a.params)
	elseif type(a) ~= "string" then
		return loadLoadable(self, a)
	end
	local fileName: string = a
	local loader = self:getLoader(type_, fileName)
	if loader == nil then
		raise("ArcRuntimeException", "No loader for type: " .. simpleName(type_))
	end

	-- reset stats
	if self.loadQueue.size == 0 then
		self.loaded = 0
		self.toLoad = 0
		self.peakTasks = 0
	end

	-- check if an asset with the same name but a different type has already been added.
	local function check(found: any, where: string)
		if found ~= type_ then
			raise(
				"ArcRuntimeException",
				`Asset with name '{fileName}' already {where}, but has different type (expected: {simpleName(type_)}, found: {simpleName(
					found
				)})`
			)
		end
	end

	-- check preload queue
	for i = 0, self.loadQueue.size - 1 do
		local desc = self.loadQueue:get(i)
		if desc.fileName == fileName then
			check(desc.type, "in preload queue")
		end
	end

	-- check task list
	for i = 0, self.tasks.size - 1 do
		local desc = self.tasks:get(i).assetDesc
		if desc.fileName == fileName then
			check(desc.type, "in task list")
		end
	end

	-- check loaded assets
	local otherType = self.assetTypes:get(fileName)
	if otherType ~= nil then
		check(otherType, "loaded")
	end

	self.toLoad += 1
	local assetDesc = AssetDescriptor.new(fileName, type_, parameter)
	self.loadQueue:add(assetDesc)
	return assetDesc
end

local function incrementRefCountedDependencies(self: AssetManager, parent: string)
	local dependencies = self.assetDependencies:get(parent)
	if dependencies == nil then
		return
	end

	for _, dependency in dependencies do
		local assetRef = ofType(self, self.assetTypes:get(dependency)):get(dependency)
		assetRef.count += 1
		incrementRefCountedDependencies(self, dependency)
	end
end

-- Adds an AssetLoadingTask to the task stack for the given asset.
local function addTask(self: AssetManager, assetDesc: AssetDescriptor)
	local loader = self:getLoader(assetDesc.type, assetDesc.fileName)
	if loader == nil then
		raise("ArcRuntimeException", "No loader for type: " .. simpleName(assetDesc.type))
	end
	self.tasks:add(AssetLoadingTask.new(self, assetDesc, loader, self.executor))
	self.peakTasks += 1
end

-- Removes a task from the loadQueue and adds it to the task stack. If the asset is already loaded (which can happen if it
-- was a dependency of a previously loaded asset) its reference count will be increased.
local function nextTask(self: AssetManager)
	local assetDesc = self.loadQueue:removeInt(0)

	-- if the asset not meant to be reloaded and is already loaded, increase its reference count
	if self:isLoaded(assetDesc.fileName) then
		local assetRef = ofType(self, self.assetTypes:get(assetDesc.fileName)):get(assetDesc.fileName)
		assetRef.count += 1
		incrementRefCountedDependencies(self, assetDesc.fileName)
		if assetDesc.params ~= nil and assetDesc.params.loadedCallback ~= nil then
			assetDesc.params.loadedCallback(self, assetDesc.fileName, assetDesc.type)
		end
		self.loaded += 1
	else
		-- else add a new task for the asset.
		addTask(self, assetDesc)
	end
end

-- Updates the current task on the top of the task stack. Returns true if the asset is loaded or the task was cancelled.
local function updateTask(self: AssetManager): boolean
	local current = self.tasks:peek()

	local complete = true
	local ok, e = pcall(function(): any
		complete = current.cancel or current:update()
		return nil
	end)
	if not ok then
		current.cancel = true
		self:taskFailed(current.assetDesc, e)
	end

	-- if the task has been cancelled or has finished loading
	if complete then
		-- increase the number of loaded assets and pop the task from the stack
		if self.tasks.size == 1 then
			self.loaded += 1
			self.peakTasks = 0
		end
		self.tasks:pop()

		if current.cancel then
			return true
		end

		local assetDesc = current.assetDesc
		self:addAsset(assetDesc.fileName, assetDesc.type, current:getAsset())

		-- otherwise, if a listener was found in the parameter invoke it
		if assetDesc.params ~= nil and assetDesc.params.loadedCallback ~= nil then
			assetDesc.params.loadedCallback(self, assetDesc.fileName, assetDesc.type)
		end

		assetDesc.loaded(current:getAsset())

		return true
	end
	return false
end

-- Handles a runtime/loading error in update() by optionally invoking the AssetErrorListener.
local function handleTaskError(self: AssetManager, e: any)
	local t = Throwable.of(e)
	local function rethrow()
		error(Throwable.new("arc.util.ArcRuntimeException", Throwable.toString(t), t), 0)
	end
	if self.tasks:isEmpty() then
		rethrow()
	end

	-- pop the faulty task from the stack
	local current = self.tasks:pop()
	local assetDesc = current.assetDesc

	-- remove all dependencies
	if current.dependenciesLoaded and current.dependencies ~= nil then
		for _, desc in current.dependencies do
			self:unload(desc.fileName)
		end
	end

	-- clear the rest of the stack
	self.tasks:clear()

	-- inform the listener that something bad happened
	if self.listener ~= nil then
		self.listener(assetDesc, t)
	end

	if assetDesc.errored ~= nil then
		assetDesc.errored(t)
	else
		rethrow()
	end
end

local function updateOnce(self: AssetManager): boolean
	if self.tasks.size == 0 then
		-- loop until we have a new task ready to be processed
		while self.loadQueue.size ~= 0 and self.tasks.size == 0 do
			nextTask(self)
		end
		-- have we not found a task? We are done!
		if self.tasks.size == 0 then
			return true
		end
	end
	return updateTask(self) and self.loadQueue.size == 0 and self.tasks.size == 0
end

-- Updates the AssetManager, keeping it loading any assets in the preload queue. With millis, updates it continuously for
-- the specified number of milliseconds, or less if all loading tasks are complete. Returns true if all loading is
-- finished.
function AssetManager.update(self: AssetManager, millis: number?): boolean
	if millis ~= nil then
		local endTime = Time.millis() + millis
		while true do
			local done = self:update()
			if done or Time.millis() > endTime then
				return done
			end
		end
	end
	local ok, result = pcall(updateOnce, self)
	if not ok then
		handleTaskError(self, result)
		return self.loadQueue.size == 0
	end
	return result
end

-- The descriptor of the asset that is currently being processed. May return nil if nothing is being loaded.
function AssetManager.getCurrentLoading(self: AssetManager): AssetDescriptor?
	if self.tasks.size > 0 then
		return self.tasks:first().assetDesc
	end
	return nil
end

-- Returns true when all assets are loaded.
function AssetManager.isFinished(self: AssetManager): boolean
	return self.loadQueue.size == 0 and self.tasks.size == 0
end

-- Blocks until all assets are loaded.
function AssetManager.finishLoading(self: AssetManager)
	local done = false
	while not done do
		done = self:update()
	end
end

-- Blocks until the specified asset, a file name or an AssetDescriptor, is loaded.
function AssetManager.finishLoadingAsset(self: AssetManager, a: string | AssetDescriptor)
	local fileName = if type(a) == "string" then a else a.fileName
	while not self:isLoaded(fileName) do
		self:update()
		if self:isFinished() and not self:isLoaded(fileName) then
			error(`AssetManager.finishLoadingAsset: nothing is loading {fileName}`, 2)
		end
	end
end

local function injectDependency(self: AssetManager, parentAssetFilename: string, dependendAssetDesc: AssetDescriptor)
	-- add the asset as a dependency of the parent asset
	local dependencies = self.assetDependencies:get(parentAssetFilename)
	if dependencies == nil then
		dependencies = Seq.new()
		self.assetDependencies:put(parentAssetFilename, dependencies)
	end
	dependencies:add(dependendAssetDesc.fileName)

	-- if the asset is already loaded, increase its reference count.
	if self:isLoaded(dependendAssetDesc.fileName) then
		local assetRef = ofType(self, self.assetTypes:get(dependendAssetDesc.fileName)):get(dependendAssetDesc.fileName)
		assetRef.count += 1
		incrementRefCountedDependencies(self, dependendAssetDesc.fileName)
	else
		-- else add a new task for the asset.
		addTask(self, dependendAssetDesc)
	end
end

function AssetManager.injectDependencies(self: AssetManager, parentAssetFilename: string, dependendAssetDescs: any)
	local injected = self.injected
	for _, desc in dependendAssetDescs do
		if injected:contains(desc.fileName) then
			continue -- Ignore subsequent dependencies if there are duplicates.
		end
		injected:add(desc.fileName)
		injectDependency(self, parentAssetFilename, desc)
	end
	injected:clear()
end

-- Adds an asset to this AssetManager.
function AssetManager.addAsset(self: AssetManager, fileName: string, type_: any, asset: any)
	-- add the asset to the filename lookup
	self.assetTypes:put(fileName, type_)

	-- add the asset to the type lookup
	local typeToAssets = self.assets[type_]
	if typeToAssets == nil then
		typeToAssets = ObjectMap.new()
		self.assets[type_] = typeToAssets
		table.insert(self.byType, type_)
	end
	-- Java's RefCountedContainer.
	if asset == nil then
		raise("IllegalArgumentException", "Object must not be null")
	end
	typeToAssets:put(fileName, { object = asset, count = 1 })
end

-- Called when a task throws an exception during loading. The default implementation rethrows the exception. A subclass may
-- supress the default implementation when loading assets where loading failure is recoverable.
function AssetManager.taskFailed(_self: AssetManager, _assetDesc: AssetDescriptor, ex: any)
	error(ex, 0)
end

-- Sets a new AssetLoader for the given type: setLoader(type, loader), or setLoader(type, suffix, loader), with the suffix
-- the filename must have for this loader to be used, or nil to specify the default loader.
function AssetManager.setLoader(self: AssetManager, type_: any, a: any, b: any?)
	local suffix: string?, loader: any = nil, a
	if type(a) == "string" or a == nil then
		suffix, loader = a, b
	end
	if type_ == nil then
		raise("IllegalArgumentException", "type cannot be null.")
	end
	if loader == nil then
		raise("IllegalArgumentException", "loader cannot be null.")
	end
	local loaders = self.loaders[type_]
	if loaders == nil then
		loaders = ObjectMap.new()
		self.loaders[type_] = loaders
	end
	loaders:put(suffix or "", loader)
end

-- The number of loaded assets.
function AssetManager.getLoadedAssets(self: AssetManager): number
	return self.assetTypes.size
end

-- The number of currently queued assets.
function AssetManager.getQueuedAssets(self: AssetManager): number
	return self.loadQueue.size + self.tasks.size
end

-- The progress in percent of completion.
function AssetManager.getProgress(self: AssetManager): number
	if self.toLoad == 0 then
		return 1
	end
	local fractionalLoaded = f32(self.loaded)
	if self.peakTasks > 0 then
		fractionalLoaded = f32(fractionalLoaded + f32((self.peakTasks - self.tasks.size) / f32(self.peakTasks)))
	end
	return Num.min(1, f32(fractionalLoaded / f32(self.toLoad)))
end

-- Sets an AssetErrorListener to be invoked in case loading an asset failed, or nil.
function AssetManager.setErrorListener(self: AssetManager, listener: AssetErrorListener?)
	self.listener = listener
end

-- Disposes all assets in the manager and stops all asynchronous loading.
function AssetManager.dispose(self: AssetManager)
	self:clear()
	Threads.await(self.executor)
end

-- Clears and disposes all assets and the preloading queue.
function AssetManager.clear(self: AssetManager)
	self.loadQueue:clear()
	local done = false
	while not done do
		done = self:update()
	end

	local dependencyCount = ObjectIntMap.new()
	while self.assetTypes.size > 0 do
		-- for each asset, figure out how often it was referenced
		dependencyCount:clear()
		local assets = self.assetTypes:keys():toSeq()
		for _, asset in assets do
			dependencyCount:put(asset, 0)
		end

		for _, asset in assets do
			local dependencies = self.assetDependencies:get(asset)
			if dependencies == nil then
				continue
			end
			for _, dependency in dependencies do
				dependencyCount:put(dependency, dependencyCount:get(dependency, 0) + 1)
			end
		end

		-- only dispose of assets that are root assets (not referenced)
		for _, asset in assets do
			if dependencyCount:get(asset, 0) == 0 then
				self:unload(asset)
			end
		end
	end

	self.assets = {}
	self.byType = {}
	self.assetTypes:clear()
	self.assetDependencies:clear()
	self.loaded = 0
	self.toLoad = 0
	self.peakTasks = 0
	self.loadQueue:clear()
	self.tasks:clear()
end

local function container(self: AssetManager, fileName: string): any
	local type_ = self.assetTypes:get(fileName)
	if type_ == nil then
		raise("ArcRuntimeException", "Asset not loaded: " .. fileName)
	end
	return self.assets[type_]:get(fileName)
end

-- Returns the reference count of an asset.
function AssetManager.getReferenceCount(self: AssetManager, fileName: string): number
	return container(self, fileName).count
end

-- Sets the reference count of an asset.
function AssetManager.setReferenceCount(self: AssetManager, fileName: string, refCount: number)
	container(self, fileName).count = refCount
end

-- A string containing ref count and dependency information for all assets.
function AssetManager.getDiagnostics(self: AssetManager): string
	local sb = {}
	for _, fileName in self.assetTypes:keys() do
		local type_ = self.assetTypes:get(fileName)
		local assetRef = self.assets[type_]:get(fileName)
		local dependencies = self.assetDependencies:get(fileName)

		table.insert(sb, `{fileName}, {simpleName(type_)}, refs: {assetRef.count}`)

		if dependencies ~= nil then
			table.insert(sb, ", deps: [")
			for _, dep in dependencies do
				table.insert(sb, dep .. ",")
			end
			table.insert(sb, "]")
		end
		table.insert(sb, "\n")
	end
	return table.concat(sb)
end

-- The file names of all loaded assets.
function AssetManager.getAssetNames(self: AssetManager): any
	return self.assetTypes:keys():toSeq()
end

-- The dependencies of an asset or nil if the asset has no dependencies.
function AssetManager.getDependencies(self: AssetManager, fileName: string): any
	return self.assetDependencies:get(fileName)
end

-- The type of a loaded asset.
function AssetManager.getAssetType(self: AssetManager, fileName: string): any
	return self.assetTypes:get(fileName)
end

return AssetManager
