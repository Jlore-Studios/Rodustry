--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Saves.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a save's date is in UTC unless the host says how to write one; a headless game draws no pictures of its saves; an autosave is deflated beside a host's frames (saveBeside).

-- A client's saves: the list of them, the one that is played, autosaving, and which save is which sector's.
--
-- The translation:
--   - SaveSlot, an inner class, is Saves.SaveSlot, and keeps its Saves: SaveSlot.new(saves, file).
--   - Playtimes and dates, Java's longs of milliseconds, are numbers, as SaveMeta's are.
--   - load() reads the saves one after another, not on Vars.mainExecutor, and a save's picture is written on
--     Core.executor, which does what it is given there and then.
--   - Java's DateFormats know the device's language and time zone. Here dateFormat, and nameFormat for Control, are
--     functions of a time for a host to replace, and without one a date is as Java writes it in English and UTC.
local ByteArrayInputStream = require("../java/ByteArrayInputStream")
local Core = require("../arc/Core")
local DataInputStream = require("../java/DataInputStream")
local Events = require("../arc/Events")
local EventType = require("./EventType")
local Fi = require("../arc/files/Fi")
local GameState = require("../core/GameState")
local IntSet = require("../arc/struct/IntSet")
local Log = require("../arc/util/Log")
local Long = require("../java/Long")
local Num = require("../java/Num")
local ObjectSet = require("../arc/struct/ObjectSet")
local Planets = require("../content/Planets")
local SaveIO = require("../io/SaveIO")
local SaveOptions = require("../io/SaveOptions")
local SavePreviewLoader = require("../io/SavePreviewLoader")
local SectorInfo = require("./SectorInfo")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Texture = require("../arc/graphics/Texture")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Vars = require("../Vars") :: any
local Zlib = require("../java/Zlib")

local State = GameState.State

local Saves = {}
Saves.__index = Saves

local SaveSlot = {}
SaveSlot.__index = SaveSlot
Saves.SaveSlot = SaveSlot

export type SaveSlot = typeof(setmetatable(
	{} :: {
		file: Fi.Fi,
		requestedPreview: boolean,
		-- A SaveMeta, once the save is read or written.
		meta: any,
		outer: any,
		-- What the file is to have, not deflated yet (capture), or nil if it has the last that was saved. Not upstream's.
		raw: buffer?,
	},
	SaveSlot
))

export type Saves = typeof(setmetatable(
	{} :: {
		saves: Seq.Seq,
		current: SaveSlot?,
		lastSectorSave: SaveSlot?,
		saving: boolean,
		time: number,
		totalPlaytime: number,
		lastTimestamp: number,
	},
	Saves
))

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

type Date = { year: number, month: string, day: number, hour: number, minute: number, second: number, half: string }

-- A time in milliseconds since 1970 as a date in UTC.
local function dateOf(millis: number): Date
	local seconds = millis // 1000
	local inDay = seconds % 86400
	-- The day in the Gregorian calendar, by eras of 400 years that begin in March.
	local z = seconds // 86400 + 719468
	local era = z // 146097
	local doe = z % 146097
	local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
	local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
	local mp = (5 * doy + 2) // 153
	local month = if mp < 10 then mp + 3 else mp - 9
	local hour = inDay // 3600
	return {
		year = yoe + era * 400 + (if month <= 2 then 1 else 0),
		month = MONTHS[month],
		day = doy - (153 * mp + 2) // 5 + 1,
		-- Of twelve, from 12 to 11.
		hour = (hour + 11) % 12 + 1,
		minute = inDay // 60 % 60,
		second = inDay % 60,
		half = if hour < 12 then "AM" else "PM",
	}
end

-- A save's date: "Dec 3, 2026, 7:05:09 PM", with the narrow no-break space Java has before PM.
function Saves.dateFormat(millis: number): string
	local d = dateOf(millis)
	return string.format(
		"%s %d, %d, %d:%02d:%02d\226\128\175%s",
		d.month,
		d.day,
		d.year,
		d.hour,
		d.minute,
		d.second,
		d.half
	)
end

-- The date in a new game's save's name, which Control writes as "MMM dd h:mm": "Dec 03 7:05".
function Saves.nameFormat(millis: number): string
	local d = dateOf(millis)
	return string.format("%s %02d %d:%02d", d.month, d.day, d.hour, d.minute)
end

-- new IOException(cause)
local function ioException(err: any): Throwable.Throwable
	local cause = Throwable.of(err)
	return Throwable.new("java.io.IOException", cause:toString(), cause)
end

function Saves.new(): Saves
	local self: Saves = setmetatable({
		saves = Seq.new(),
		current = nil :: SaveSlot?,
		lastSectorSave = nil :: SaveSlot?,
		saving = false,
		time = 0,
		totalPlaytime = 0,
		lastTimestamp = 0,
	}, Saves)
	Core.assets:setLoader(Texture, ".spreview", SavePreviewLoader.new())

	Events.on(EventType.StateChangeEvent, function(event: any)
		if event.to == State.menu then
			self.totalPlaytime = 0
			self.lastTimestamp = 0
			self.current = nil
		end
	end)
	return self
end

local function clearOldMegabaseSectors(self: Saves)
	local serpuloRemoval = IntSet.with(27, 245, 244, 243, 242, 247, 246, 237, 150, 157, 138, 251, 103)

	-- clear old megabase sectors from the beta period
	self.saves:removeAll(function(s: SaveSlot): boolean
		local sector = s:getSector()
		if
			sector ~= nil
			and sector.planet == Planets.serpulo
			and serpuloRemoval:contains(sector.id)
			and s.meta.build < 157
			and s.meta.build > 146
		then
			sector:clearInfo()
			s.file:delete()
			return true
		end
		return false
	end)
end

type Remap = {
	-- slot of source sector to move file for
	slot: SaveSlot,
	-- file in the temp folder
	sourceFile: Fi.Fi,
	sourceSector: any,
	-- sector info from source sector to move into
	sourceInfo: any,
	-- file to copy to
	destFile: Fi.Fi,
	-- destination sector to move to
	destSector: any,
}

function Saves.load(self: Saves)
	local saves = self.saves
	for _, slot: SaveSlot in saves do
		-- The files may be others now.
		slot.raw = nil
	end
	saves:clear()

	Vars.saveDirectory:walk(function(file: Fi.Fi)
		if string.find(file:name(), "backup", 1, true) == nil and SaveIO.isSaveValid(file) then
			local ok, err = pcall(function()
				local slot = SaveSlot.new(self, file)
				slot.meta = SaveIO.getMeta(file)
				saves:add(slot)
			end)
			if not ok then
				Log.errThrowable(Throwable.of(err))
			end
		end
	end)

	clearOldMegabaseSectors(self)

	self.lastSectorSave = saves:find(function(s: SaveSlot): boolean
		return s:isSector() and s:getName() == Core.settings:getString("last-sector-save", "<none>")
	end)

	local remaps: { Remap } = {}
	local remapped = ObjectSet.new()

	-- automatically assign sector save slots
	for _, slot: SaveSlot in saves do
		local sector = slot:getSector()
		if sector == nil then
			continue
		end

		local name = slot.meta.tags:get("sectorPreset")
		local remapTarget: any = nil

		if name ~= nil then
			if name ~= "" then -- if this save had a preset defined...
				local preset = Vars.content:sector(name)
				-- ...place it in the right sector according to its preset
				if preset ~= nil and preset.sector ~= sector and preset.requireUnlock then
					remapTarget = preset.sector
				end
			end
		else -- there was no sector preset in the meta at all, which means this is a legacy save that may need mapping
			local target = Vars.content:sectors():find(function(s: any): boolean
				return s.planet == sector.planet and s.originalPosition == sector.id
			end)
			-- there is indeed a sector preset that used to have this ID, and it needs remapping!
			if target ~= nil and target.sector ~= sector and target.requireUnlock then
				remapTarget = target.sector
			end
		end

		if remapTarget ~= nil then
			-- if the file name matches the destination of the remap, assume it has already been remapped, and skip the
			-- file movement procedure
			if not slot.file:equals(self:getSectorFile(remapTarget)) then
				Log.info("Remapping sector: @ -> @ (@)", { sector.id, remapTarget.id, remapTarget.preset })

				local ok, err = pcall(function()
					local info = Core.settings:getJson(
						`{sector.planet.name}-s-{sector.id}-info`,
						SectorInfo :: any,
						SectorInfo.new
					)
					local tmpRemapFile =
						Vars.saveDirectory:child(`remap_{sector.planet.name}_{sector.id}.{Vars.saveExtension}`)
					slot.file:moveTo(tmpRemapFile)

					table.insert(remaps, {
						slot = slot,
						sourceFile = tmpRemapFile,
						sourceSector = sector,
						sourceInfo = info,
						destFile = self:getSectorFile(remapTarget),
						destSector = remapTarget,
					})
					remapped:add(remapTarget)
				end)
				if not ok then
					Log.errThrowable(
						`Failed to move sector files when remapping: {sector.id} -> {remapTarget.id}`,
						Throwable.of(err)
					)
				end
			end

			remapTarget.save = slot
			slot.meta.rules.sector = remapTarget
		else
			if sector.save ~= nil then
				Log.warn("Sector @ has two corresponding saves: @ and @", { sector, sector.save.file, slot.file })
			end
			sector.save = slot
		end
	end

	-- process remaps later to allow swaps of sectors
	for _, remap in remaps do
		if remap.sourceSector.planet == Planets.serpulo then
			Vars.hadSerpuloRemaps = true
		end
		local remapTarget = remap.destSector

		-- overwrite the target sector's info with the save's info
		Core.settings:putJson(`{remapTarget.planet.name}-s-{remapTarget.id}-info`, remap.sourceInfo)
		remapTarget:loadInfo()

		remapTarget.save = remap.slot
		local ok, err = pcall(function()
			-- move file from tmp directory back into the correct location
			remap.sourceFile:moveTo(remap.destFile)
			remap.slot.file = remap.destFile
		end)
		if not ok then
			Log.errThrowable(
				`Failed to move back sector files when remapping: {remap.sourceSector.id} -> {remapTarget.id}`,
				Throwable.of(err)
			)
		end

		-- clear the info, assuming it wasn't a sector that got mapped to
		if not remapped:contains(remap.sourceSector) then
			remap.sourceSector:clearInfo()
		end
	end
end

function Saves.getLastSector(self: Saves): SaveSlot?
	return self.lastSectorSave
end

function Saves.getCurrent(self: Saves): SaveSlot?
	return self.current
end

function Saves.update(self: Saves)
	local state = Vars.state
	if self.current ~= nil and state:isGame() and not (state:isPaused() and Core.scene:hasDialog()) then
		if self.lastTimestamp ~= 0 then
			local change = Time.timeSinceMillis(self.lastTimestamp)
			self.totalPlaytime += change
			if state:isCampaign() then
				state:getPlanet():getStats().playtime += change
			end
		end
		self.lastTimestamp = Time.millis()
	end

	local current = self.current
	if state:isGame() and not state.gameOver and current ~= nil and current:isAutosave() then
		self.time = Num.f32(self.time + Time.delta)
		if self.time > Core.settings:getInt("saveinterval") * 60 and not Vars.disableSave then
			self.saving = true

			local ok, err = pcall(current.saveBeside, current)
			if not ok then
				Log.errThrowable(Throwable.of(err))
			end

			Time.runTask(3, function()
				self.saving = false
			end)

			self.time = 0
		end
	else
		self.time = 0
	end
end

function Saves.getTotalPlaytime(self: Saves): number
	return self.totalPlaytime
end

function Saves.resetSave(self: Saves)
	self.current = nil
end

function Saves.isSaving(self: Saves): boolean
	return self.saving
end

function Saves.getSectorFile(_self: Saves, sector: any): Fi.Fi
	return Vars.saveDirectory:child(`sector-{sector.planet.name}-{sector.id}.{Vars.saveExtension}`)
end

function Saves.saveSector(self: Saves, sector: any)
	if sector.save == nil then
		sector.save = SaveSlot.new(self, self:getSectorFile(sector))
		sector.save:setName(sector.save.file:nameWithoutExtension())
		self.saves:add(sector.save)
	end
	sector.save:setAutosave(true)
	sector.save:save()
	self.lastSectorSave = sector.save
	Core.settings:put("last-sector-save", sector.save:getName())
end

function Saves.addSave(self: Saves, name: string): SaveSlot
	local slot = SaveSlot.new(self, self:getNextSlotFile())
	slot:setName(name)
	self.saves:add(slot)
	slot:save()
	return slot
end

function Saves.importSave(self: Saves, file: Fi.Fi): SaveSlot
	local slot = SaveSlot.new(self, self:getNextSlotFile())
	slot:importFile(file)
	slot:setName(file:nameWithoutExtension())

	self.saves:add(slot)
	slot.meta = SaveIO.getMeta(slot.file)
	self.current = slot
	return slot
end

function Saves.getNextSlotFile(_self: Saves): Fi.Fi
	local i = 0
	local file = Vars.saveDirectory:child(`{i}.{Vars.saveExtension}`)
	while file:exists() do
		i += 1
		file = Vars.saveDirectory:child(`{i}.{Vars.saveExtension}`)
	end
	return file
end

function Saves.getSaveSlots(self: Saves): Seq.Seq
	return self.saves
end

function Saves.deleteAll(self: Saves)
	for _, slot: SaveSlot in self.saves:copy() do
		if not slot:isSector() then
			slot:delete()
		end
	end
end

function SaveSlot.new(outer: any, file: Fi.Fi): SaveSlot
	return setmetatable(
		{ file = file, requestedPreview = false, meta = nil :: any, outer = outer, raw = nil :: buffer? },
		SaveSlot
	)
end

local function index(self: SaveSlot): string
	return self.file:nameWithoutExtension()
end

local function previewFile(self: SaveSlot): Fi.Fi
	return Vars.mapPreviewDirectory:child(`save_slot_{index(self)}.png`)
end

local function loadPreviewFile(self: SaveSlot): Fi.Fi
	local file = previewFile(self)
	return file:sibling(file:name() .. ".spreview")
end

-- beside: a bit in each of the host's frames, if it can.
local function savePreview(self: SaveSlot, beside: boolean?)
	-- Upstream's server keeps no slots. Ours does, a campaign's, and has no minimap to take a picture of.
	if Vars.headless then
		return
	end
	if Core.assets:isLoaded(loadPreviewFile(self):path()) then
		Core.assets:unload(loadPreviewFile(self):path())
	end
	local function write(pixmap: any?): any
		local ok, err = pcall(function()
			previewFile(self):writePng(pixmap or Vars.renderer.minimap:getPixmap())
			self.requestedPreview = false
		end)
		if not ok then
			Log.errThrowable(Throwable.of(err))
		end
		return nil
	end
	if beside then
		-- As it is now: the world may be another by then.
		local ok, pixmap = pcall(function(): any
			return Vars.renderer.minimap:getPixmap():copy()
		end)
		Threads.beside(function()
			write(if ok then pixmap else nil)
		end)
	else
		Core.executor:submit(write)
	end
end

-- Loads the save, into the world unless another context is given.
function SaveSlot.load(self: SaveSlot, context: any?)
	self:settle()
	local ok, err = pcall(function()
		SaveIO.load(self.file, context)
		self.meta = SaveIO.getMeta(self.file)
		self.outer.current = self
		self.outer.totalPlaytime = self.meta.timePlayed
		savePreview(self)
	end)
	if not ok then
		error(SaveIO.saveException(err), 0)
	end
end

function SaveSlot.save(self: SaveSlot)
	local prev = self.outer.totalPlaytime

	self.raw = nil
	SaveIO.save(self.file)
	self.meta = SaveIO.getMeta(self.file)
	if Vars.state:isGame() then
		self.outer.current = self
	end

	self.outer.totalPlaytime = prev
	savePreview(self)
end

-- Not upstream's: takes the world as it is now, so that the slot is what save() makes it, and returns it for the file, which stays as it was. Whoever
-- calls it hands what it returns to store(), deflated, or settle() does. options: with what was written ahead, if anything was (SaveAhead).
function SaveSlot.capture(self: SaveSlot, options: any?): buffer
	local prev = self.outer.totalPlaytime

	local raw = SaveIO.capture(options)
	-- written just now, so its rules can be read
	self.meta = SaveIO.getMeta(DataInputStream.new(ByteArrayInputStream.new(raw)), true)
	if Vars.state:isGame() then
		self.outer.current = self
	end

	self.outer.totalPlaytime = prev
	self.raw = raw
	return raw
end

-- Not upstream's: the file has what capture() returned, unless something newer came since.
function SaveSlot.store(self: SaveSlot, raw: buffer, deflated: buffer)
	if self.raw == raw then
		self.raw = nil
		SaveIO.saveBytes(self.file, deflated)
	end
end

-- Not upstream's: the file is the last that was saved. Whoever reads it calls this first.
function SaveSlot.settle(self: SaveSlot)
	if self.raw ~= nil then
		self:store(self.raw, Zlib.deflate(self.raw))
	end
end

-- Not upstream's: save(), whose longest part a host has beside its frames (Threads.beside). Without such a host it is done at once.
function SaveSlot.saveBeside(self: SaveSlot)
	local raw = self:capture()
	Threads.beside(function()
		if self.raw ~= raw then
			return
		end
		local ok, err = pcall(function()
			self:store(raw, Zlib.deflate(raw))
		end)
		if not ok then
			Log.errThrowable(Throwable.of(err))
		end
	end)
	savePreview(self, true)
end

function SaveSlot.previewTexture(self: SaveSlot): any
	if not previewFile(self):exists() then
		return nil
	elseif Core.assets:isLoaded(loadPreviewFile(self):path()) then
		return Core.assets:get(loadPreviewFile(self):path())
	elseif not self.requestedPreview then
		Core.assets:load(loadPreviewFile(self):path(), Texture)
		self.requestedPreview = true
	end
	return nil
end

function SaveSlot.isHidden(self: SaveSlot): boolean
	return self:isSector()
end

function SaveSlot.getPlayTime(self: SaveSlot): string
	return Strings.formatMillis(
		Long.fromNumber(if self.outer.current == self then self.outer.totalPlaytime else self.meta.timePlayed)
	)
end

function SaveSlot.getTimestamp(self: SaveSlot): number
	return self.meta.timestamp
end

function SaveSlot.getDate(self: SaveSlot): string
	return Saves.dateFormat(self.meta.timestamp)
end

function SaveSlot.getMap(self: SaveSlot): any
	return self.meta.map
end

function SaveSlot.cautiousLoad(self: SaveSlot, run: () -> ())
	local mods = Seq.with(table.unpack(self:getMods()))
	mods:removeAll(Vars.mods:getModStrings())

	if not mods:isEmpty() then
		Vars.ui:showConfirm("@warning", Core.bundle:format("mod.missing", { mods:toString("\n") }), run)
	else
		run()
	end
end

function SaveSlot.getName(self: SaveSlot): string
	return Core.settings:getString(`save-{index(self)}-name`, "untitled")
end

function SaveSlot.setName(self: SaveSlot, name: string)
	Core.settings:put(`save-{index(self)}-name`, name)
end

function SaveSlot.getMods(self: SaveSlot): { string }
	return self.meta.mods
end

function SaveSlot.getSector(self: SaveSlot): any
	return if self.meta == nil or self.meta.rules == nil then nil else self.meta.rules.sector
end

function SaveSlot.isSector(self: SaveSlot): boolean
	return self:getSector() ~= nil
end

function SaveSlot.mode(self: SaveSlot): any
	return self.meta.rules:mode()
end

function SaveSlot.getBuild(self: SaveSlot): number
	return self.meta.build
end

function SaveSlot.getWave(self: SaveSlot): number
	return self.meta.wave
end

function SaveSlot.isAutosave(self: SaveSlot): boolean
	return Core.settings:getBool(`save-{index(self)}-autosave`, true)
end

function SaveSlot.setAutosave(self: SaveSlot, save: boolean)
	Core.settings:put(`save-{index(self)}-autosave`, save)
end

function SaveSlot.isBeingPlayed(self: SaveSlot): boolean
	return self.outer:getCurrent() == self
end

function SaveSlot.hasExternalAssets(self: SaveSlot): boolean
	return self.meta.tags:getBool("hasExternalAssets")
end

function SaveSlot.importFile(self: SaveSlot, from: Fi.Fi)
	self.raw = nil
	local ok, err = pcall(function()
		from:copyTo(self.file)
		if previewFile(self):exists() then
			self.requestedPreview = false
			previewFile(self):delete()
		end
	end)
	if not ok then
		error(ioException(err), 0)
	end
end

function SaveSlot.exportFile(self: SaveSlot, to: Fi.Fi)
	local ok, err = pcall(function()
		if self:isBeingPlayed() and self:hasExternalAssets() then
			local options = SaveOptions.new()
			options.embedAssets = true
			SaveIO.write(to, options)
		else
			self:settle()
			self.file:copyTo(to)
		end
	end)
	if not ok then
		error(ioException(err), 0)
	end
end

function SaveSlot.delete(self: SaveSlot)
	self.raw = nil
	local backup = SaveIO.backupFileFor(self.file)
	if backup:exists() then
		backup:delete()
	end
	self.file:delete()
	self.outer.saves:remove(self, true)
	if self == self.outer.current then
		self.outer.current = nil
	end

	if Core.assets:isLoaded(loadPreviewFile(self):path()) then
		Core.assets:unload(loadPreviewFile(self):path())
	end
end

return Saves
