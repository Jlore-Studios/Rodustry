--!strict
-- Rodustry: derived from Arc arc-core/src/arc/assets/AssetLoadingTask.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau; what an executor runs is done at once.

-- Responsible for loading an asset through an AssetLoader based on an AssetDescriptor.
-- @author mzechner
--
-- An executor runs a task as it's submitted (Threads), so an asynchronous loader's asset takes two updates, or four with
-- dependencies, where Java's takes as many as its thread needs.
local AssetDescriptor = require("./AssetDescriptor")
local SynchronousAssetLoader = require("./loaders/SynchronousAssetLoader")
local Throwable = require("../../java/Throwable")
local Time = require("../util/Time")

type AssetDescriptor = AssetDescriptor.AssetDescriptor

local AssetLoadingTask = {}
AssetLoadingTask.__index = AssetLoadingTask

export type AssetLoadingTask = any

function AssetLoadingTask.new(manager: any, assetDesc: AssetDescriptor, loader: any, threadPool: any): AssetLoadingTask
	return setmetatable({
		manager = manager,
		assetDesc = assetDesc,
		loader = loader,
		executor = threadPool,
		startTime = Time.nanos(),
		asyncDone = false,
		dependenciesLoaded = false,
		dependencies = nil,
		depsFuture = nil,
		loadFuture = nil,
		asset = nil,
		ticks = 0,
		cancel = false,
	}, AssetLoadingTask)
end

local function resolve(loader: any, assetDesc: AssetDescriptor): any
	if assetDesc.file == nil then
		assetDesc.file = loader:resolve(assetDesc.fileName)
	end
	return assetDesc.file
end

local function removeDuplicates(array: any)
	local ordered = array.ordered
	array.ordered = true
	local i = 0
	while i < array.size do
		local fn = array:get(i).fileName
		local type_ = array:get(i).type
		for j = array.size - 1, i + 1, -1 do
			if type_ == array:get(j).type and fn == array:get(j).fileName then
				array:removeInt(j)
			end
		end
		i += 1
	end
	array.ordered = ordered
end

-- Future.get, whose task's error Java wraps in an ExecutionException.
local function await(future: any, message: string)
	local ok, e = pcall(future.get, future)
	if not ok then
		local thrown = Throwable.of(e)
		local execution = Throwable.new("java.util.concurrent.ExecutionException", Throwable.toString(thrown), thrown)
		error(Throwable.new("arc.util.ArcRuntimeException", message, execution), 0)
	end
end

-- Loads parts of the asset asynchronously if the loader is an AsynchronousAssetLoader.
function AssetLoadingTask.call(self: AssetLoadingTask)
	local loader, assetDesc = self.loader, self.assetDesc
	if not self.dependenciesLoaded then
		self.dependencies = loader:getDependencies(assetDesc.fileName, resolve(loader, assetDesc), assetDesc.params)
		if self.dependencies ~= nil then
			removeDuplicates(self.dependencies)
			self.manager:injectDependencies(assetDesc.fileName, self.dependencies)
		else
			-- if we have no dependencies, we load the async part of the task immediately.
			loader:loadAsync(self.manager, assetDesc.fileName, resolve(loader, assetDesc), assetDesc.params)
			self.asyncDone = true
		end
	else
		loader:loadAsync(self.manager, assetDesc.fileName, resolve(loader, assetDesc), assetDesc.params)
	end
end

local function handleSyncLoader(self: AssetLoadingTask)
	local loader, assetDesc = self.loader, self.assetDesc
	if not self.dependenciesLoaded then
		self.dependenciesLoaded = true
		self.dependencies = loader:getDependencies(assetDesc.fileName, resolve(loader, assetDesc), assetDesc.params)
		if self.dependencies == nil then
			self.asset = loader:load(self.manager, assetDesc.fileName, resolve(loader, assetDesc), assetDesc.params)
			return
		end
		removeDuplicates(self.dependencies)
		self.manager:injectDependencies(assetDesc.fileName, self.dependencies)
	else
		self.asset = loader:load(self.manager, assetDesc.fileName, resolve(loader, assetDesc), assetDesc.params)
	end
end

local function submit(self: AssetLoadingTask): any
	return self.executor:submit(function(): any
		self:call()
		return nil
	end)
end

local function loadSync(self: AssetLoadingTask)
	local loader, assetDesc = self.loader, self.assetDesc
	self.asset = loader:loadSync(self.manager, assetDesc.fileName, resolve(loader, assetDesc), assetDesc.params)
end

local function handleAsyncLoader(self: AssetLoadingTask)
	if not self.dependenciesLoaded then
		if self.depsFuture == nil then
			self.depsFuture = submit(self)
		elseif self.depsFuture:isDone() then
			await(self.depsFuture, "Couldn't load dependencies of asset: " .. self.assetDesc.fileName)
			self.dependenciesLoaded = true
			if self.asyncDone then
				loadSync(self)
			end
		end
	elseif self.loadFuture == nil and not self.asyncDone then
		self.loadFuture = submit(self)
	elseif self.asyncDone then
		loadSync(self)
	elseif self.loadFuture:isDone() then
		await(self.loadFuture, "Couldn't load asset: " .. self.assetDesc.fileName)
		loadSync(self)
	end
end

-- Updates the loading of the asset. In case the asset is loaded with an AsynchronousAssetLoader, the loader's loadAsync
-- method is first called through the executor. After it, the rest of the asset is loaded with loadSync. Returns true in
-- case the asset was fully loaded, false otherwise.
function AssetLoadingTask.update(self: AssetLoadingTask): boolean
	self.ticks += 1
	if SynchronousAssetLoader.instanceOf(self.loader) then
		handleSyncLoader(self)
	else
		handleAsyncLoader(self)
	end
	return self.asset ~= nil
end

function AssetLoadingTask.getAsset(self: AssetLoadingTask): any
	return self.asset
end

return AssetLoadingTask
