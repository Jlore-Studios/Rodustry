--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's saves, step by step as VectorsSaves.slots() takes it: saving, playing, autosaving, pictures, importing and
-- exporting, and which save is which sector's. Java's answers are data/upstream/vectors/save-slots.json.

local assert = require("../../assert")
local savefiles = require("../../savefiles")
local AssetManager = require("../../../src/core/arc/assets/AssetManager")
local Core = require("../../../src/core/arc/Core")
local Fi = require("../../../src/core/arc/files/Fi")
local GameState = require("../../../src/core/core/GameState")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local IntSeq = require("../../../src/core/arc/struct/IntSeq")
local JsonIO = require("../../../src/core/io/JsonIO")
local Logic = require("../../../src/core/core/Logic")
local Pixmap: any = require("../../../src/core/arc/graphics/Pixmap")
local Player: any = require("../../../src/core/entities/Player")
local Saves = require("../../../src/core/game/Saves")
local SectorInfo = require("../../../src/core/game/SectorInfo")
local SectorPresets = require("../../../src/core/content/SectorPresets") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Timer = require("../../../src/core/arc/util/Timer")
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Zlib = require("../../../src/core/java/Zlib")

local State = GameState.State

-- VectorsSaves.slot
local function slotText(slot: any): string
	local sector = slot:getSector()
	local parts: { any } = {
		slot.file:name(),
		slot:getName(),
		slot.meta.version,
		slot:getBuild(),
		slot:getWave(),
		slot:mode().name,
		#slot:getMods(),
		if sector == nil then "null" else `{sector.planet.name} {sector.id}`,
		slot:isSector(),
		slot:isHidden(),
		slot:isAutosave(),
		slot:isBeingPlayed(),
		slot:hasExternalAssets(),
		if slot:getMap() == nil then "null" else slot:getMap():plainName(),
	}
	for i, part in parts do
		parts[i] = tostring(part)
	end
	return table.concat(parts, "|")
end

-- VectorsSaves.regions, as its text.
local function regionsText(value: any): string
	if type(value) == "table" then
		local parts = {}
		for i, item in value do
			parts[i] = regionsText(item)
		end
		return `[{table.concat(parts, ", ")}]`
	end
	return if type(value) == "string" then `"{(string.gsub(value, '[\\"]', "\\%0"))}"` else tostring(value)
end

return savefiles.inGame({
	["does what Java's does, step by step"] = function()
		local posted: { () -> () } = {}
		Core.app = {
			post = function(_: any, runnable: () -> ())
				table.insert(posted, runnable)
			end,
			addListener = function() end,
			removeListener = function() end,
			isDesktop = function(): boolean
				return true
			end,
		} :: any
		Core.assets = AssetManager.new(function(path: string): any
			return Fi.new(path)
		end)
		Core.files = savefiles.assets()
		Core.camera = { position = Vec2.new() } :: any
		Core.settings = Settings.new()
		Core.settings:setJson(JsonIO.json)
		Vars.player = Player.create()
		local saves = Saves.new()
		Vars.control = { saves = saves, input = { controlGroups = { n = 10 } } }
		local input = Vars.control.input
		local picture = Pixmap.new(5, 4)
		for i = 0, 19 do
			picture:set(i % 5, i // 5, i * 0x0c0a0801 + 255)
		end
		Vars.renderer = {
			minimap = {
				getPixmap = function(): any
					return picture
				end,
				update = function() end,
			},
			blocks = { recacheBuilding = function() end, updateShadow = function() end },
		}
		Vars.saveDirectory, Vars.mapPreviewDirectory = Fi.new("data/saves"), Fi.new("data/previews")
		local folder, previews = Vars.saveDirectory, Vars.mapPreviewDirectory
		local state = Vars.state
		local delta = Time.delta
		Time.delta = 1

		local step, finish = savefiles.steps("slots")
		-- VectorsSaves.client
		local function client(name: string, body: () -> any)
			step(name, function()
				Vars.headless = false
				local ok, result = pcall(body)
				Vars.headless = true
				if not ok then
					error(result, 0)
				end
				return result
			end)
		end
		local function names(): string
			return savefiles.names(folder)
		end

		client("none", function()
			saves:load()
			return `{saves:getSaveSlots().size} {saves:getLastSector() or "null"} {saves:getCurrent() or "null"} {saves
				:getNextSlotFile()
				:name()}`
		end)
		savefiles.scene(1)
		client("added in the menu", function()
			local slot = saves:addSave("first")
			return `{slotText(slot)} {saves:getCurrent() == nil}`
		end)
		step("its files", function()
			return `{names()} {savefiles.names(previews)} {savefiles.image(
				Pixmap.new(previews:child("save_slot_0.png"))
			)}`
		end)
		savefiles.scene(2)
		state = Vars.state
		state:set(State.playing)
		client("added in a game", function()
			local slot = saves:addSave("second")
			return `{slotText(slot)} {saves:getCurrent() == saves:getSaveSlots():get(1)}`
		end)
		local first, second = saves:getSaveSlots():get(0), saves:getSaveSlots():get(1)
		client("played", function()
			saves:update()
			local before = saves:getTotalPlaytime()
			saves.lastTimestamp = Time.millis() - 3725000
			saves:update()
			local playing = second:getPlayTime()
			saves:addSave("third")
			local current: any = saves:getCurrent()
			return `{before} {playing} {saves:getTotalPlaytime() // 1000} {second:getPlayTime()} {current:getName()} {current.meta.timePlayed // 1000}`
		end)
		for _, dialog in { false, true } do
			client(`paused, {dialog}`, function()
				state:set(State.paused)
				Core.scene = {
					hasDialog = function(): boolean
						return dialog
					end,
				} :: any
				saves.totalPlaytime = 0
				saves.lastTimestamp = Time.millis() - 9000
				saves:update()
				state:set(State.playing)
				return saves:getTotalPlaytime() // 1000
			end)
		end
		Core.settings:put("saveinterval", 1)
		posted = {}
		client("autosaved", function()
			saves.time = 0
			state.wave = 1234
			for _ = 1, 60 do
				saves:update()
			end
			local current: any = saves:getCurrent()
			local before = `{current:getWave()} {saves:isSaving()}`
			saves:update()
			return `{before} {current:getWave()} {saves:isSaving()}`
		end)
		client("after it", function()
			Timer.instance():update(Time.millis() + 300, 0)
			for _, runnable in posted do
				runnable()
			end
			return saves:isSaving()
		end)
		for _, now in { "disabled", "over", "off", "none", "menu" } do
			client(`not autosaved, {now}`, function()
				local slot = saves:getSaveSlots():peek()
				saves.current = slot
				state:set(State.playing)
				state.wave = 77
				if now == "disabled" then
					Vars.disableSave = true
				elseif now == "over" then
					state.gameOver = true
				elseif now == "off" then
					slot:setAutosave(false)
				elseif now == "none" then
					saves:resetSave()
				else
					state:set(State.menu)
				end
				for _ = 1, 130 do
					saves:update()
				end
				local result =
					`{slot:getWave()} {slot:isAutosave()} {saves:getCurrent() == slot} {saves:getTotalPlaytime() == 0}`
				Vars.disableSave = false
				state.gameOver = false
				slot:setAutosave(true)
				return result
			end)
		end
		client("renamed", function()
			first:setName("another")
			return slotText(first)
		end)

		-- What a client keeps of itself.
		savefiles.scene(3)
		Vars.state:set(State.playing)
		Vars.player:set(123.5, 67.25)
		Vars.player:setTeam(Team.crux)
		input.controlledType = UnitTypes.mega
		input.controlGroups[3] = IntSeq.with(4, 5, 6)
		saves.totalPlaytime = 61000
		client("a client's save", function()
			second:save()
			return `{regionsText(savefiles.regions(savefiles.inflatedFile(second.file)))} {slotText(second)}`
		end)
		local out = Fi.new("data/exported.msav")
		client("exported", function()
			first:exportFile(out)
			return buffer.tostring(out:readBytes()) == buffer.tostring(first.file:readBytes())
		end)
		client("exported with its assets", function()
			second.meta.tags:put("hasExternalAssets", "true")
			second:exportFile(out)
			return `{regionsText(savefiles.regions(savefiles.inflatedFile(out)))} {second:hasExternalAssets()}`
		end)
		client("export of nothing", function()
			Saves.SaveSlot.new(saves, folder:child("missing.msav")):exportFile(out)
			return "done"
		end)
		client("imported", function()
			local slot = saves:importSave(out)
			return `{slotText(slot)} {saves:getCurrent() == slot} {saves:getSaveSlots().size} {names()}`
		end)
		client("import of nothing", function()
			return saves:importSave(folder:child("missing.msav")):getName()
		end)
		local text = Fi.new("data/text.msav")
		text:writeString("not a save")
		client("import of no save", function()
			return saves:importSave(text):getName()
		end)
		client("after imports", function()
			return `{saves:getSaveSlots().size} {names()} {(saves:getCurrent() :: any):getName()}`
		end)

		Vars.player:set(0, 0)
		Vars.player:setTeam(Team.sharded)
		input.controlledType = nil
		input.controlGroups = { n = 10 }
		client("loaded", function()
			second:load()
			local player, groups = Vars.player, input.controlGroups
			return `{slotText(second)} {saves:getTotalPlaytime()} {player.x} {player.y} {Core.camera.position} {player.team.name} {input.controlledType.name} {groups[3]} {groups[2] or "null"} {Vars.world:width()}`
		end)
		client("loaded and saved", function()
			return regionsText((savefiles.written()))
		end)
		client("loaded nothing", function()
			Saves.SaveSlot.new(saves, folder:child("missing.msav")):load()
			return "done"
		end)
		client("in the menu", function()
			Vars.state:set(State.playing)
			saves.current = second
			Vars.state:set(State.menu)
			return `{saves:getTotalPlaytime()} {saves:getCurrent() == nil}`
		end)

		-- Pictures.
		local seen = previews:child("save_slot_1.png")
		client("picture", function()
			local before = second:previewTexture() == nil
			Core.assets:finishLoading()
			local texture = second:previewTexture()
			return `{before} {texture.width}x{texture.height}`
		end)
		client("saved again", function()
			second:save()
			return Core.assets:isLoaded(seen:path() .. ".spreview")
		end)
		client("picture of a new save", function()
			return second:previewTexture() == nil
		end)
		Core.assets:finishLoading()
		client("picture again", function()
			return second:previewTexture() ~= nil
		end)
		client("no picture", function()
			seen:delete()
			return second:previewTexture() == nil
		end)
		client("broken picture", function()
			local broken = previews:child("save_slot_0.png")
			broken:writeString("not a picture")
			local before = first:previewTexture() == nil
			local ok, err = pcall(function()
				Core.assets:finishLoading()
			end)
			return if ok
				then `{before} {broken:exists()}`
				else `{before} {broken:exists()} {string.match(savefiles.causes(err), "^[^:]+")}`
		end)

		for _, at in
			{
				0,
				951782400000,
				951868799999,
				1709210096000,
				1766440000000,
				1798761599000,
				4107542400000,
				-1000,
				43200000,
				46799000,
			}
		do
			client(`date {at}`, function()
				first.meta.timestamp = at
				return `{first:getDate()} {first:getTimestamp()} {Saves.nameFormat(at)}`
			end)
		end

		local shown = ""
		Vars.ui = {
			showConfirm = function(_: any, title: string, message: string, confirmed: () -> ())
				shown ..= `{title} {message} `
				confirmed()
			end,
		}
		Vars.mods = {
			getModStrings = function(): any
				return Seq.new()
			end,
		}
		Core.bundle = I18NBundle.createEmptyBundle()
		for _, mods in { {}, { "one:1.0", "two:2" } } :: { { string } } do
			client(`cautious {#mods}`, function()
				first.meta.mods = mods
				shown = ""
				first:cautiousLoad(function()
					shown ..= "run"
				end)
				return shown
			end)
		end
		Vars.ui, Vars.mods = nil, nil

		-- Sectors.
		savefiles.scene(4)
		Vars.state:set(State.playing)
		local zero = SectorPresets.groundZero.sector
		-- The planets' generators, whose part in this is a client's: they draw the planet anew.
		local planets = { Vars.content:planet("serpulo"), Vars.content:planet("erekir") }
		local drawn: { any } = {}
		for i, planet in planets do
			local generator = planet.generator
			drawn[i] = { generator.beforeSaveWrite, generator.onSectorCaptured }
			generator.beforeSaveWrite = function() end
			generator.onSectorCaptured = function() end
		end
		zero.save = nil
		Vars.state.rules.sector = zero
		client("sector saved", function()
			saves:saveSector(zero)
			return `{slotText(zero.save)} {saves:getLastSector() == zero.save} {Core.settings:getString(
				"last-sector-save"
			)} {saves:getSaveSlots().size}`
		end)
		client("sector saved again", function()
			local slot = zero.save
			slot:setAutosave(false)
			saves:saveSector(zero)
			return `{zero.save == slot} {slot:isAutosave()} {saves:getSaveSlots().size} {names()}`
		end)
		client("sector captured", function()
			Vars.state.rules.waves, Vars.state.rules.attackMode = true, true
			Logic.sectorCapture()
			local kept = zero.save.meta.rules
			return `{zero.info.wasCaptured} {kept.waves} {kept.attackMode} {kept.disableWorldProcessors} {saves:getCurrent() == zero.save}`
		end)
		client("sector played", function()
			zero.planet:getStats().playtime = 0
			saves.lastTimestamp = Time.millis() - 5000
			saves:update()
			return zero.planet:getStats().playtime // 1000
		end)
		client("deleted", function()
			local file = first.file
			first:delete()
			return `{file:exists()} {saves:getSaveSlots().size} {saves:getCurrent() == zero.save} {names()}`
		end)
		client("deleted while played", function()
			saves.current = second
			second:delete()
			return `{saves:getSaveSlots().size} {saves:getCurrent() or "null"} {names()}`
		end)
		client("all deleted", function()
			saves:deleteAll()
			return `{saves:getSaveSlots().size} {names()}`
		end)

		-- Loading: each a file, its sector, its preset's name (false for none, from before saves had one), and its build.
		for _, file in folder:list() do
			file:delete()
		end
		local files: { { any } } = {
			{ "sector-serpulo-170", 170, "groundZero", 158 },
			{ "sector-serpulo-3", 3, false, 146 },
			{ "sector-serpulo-213", 213, false, 146 },
			{ "sector-serpulo-165", 165, false, 146 },
			{ "sector-serpulo-216", 216, "navalFortress", 146 },
			{ "sector-serpulo-50", 50, "", 158 },
			{ "sector-serpulo-60", 60, "nothing", 158 },
			{ "sector-serpulo-23", 21, "fungalPass", 158 },
			{ "sector-serpulo-221", 21, "fungalPass", 158 },
			{ "sector-serpulo-245", 245, "", 150 },
			{ "sector-serpulo-246", 246, "", 157 },
			{ "sector-serpulo-242", 242, "", 146 },
			{ "sector-serpulo-95", 95, "fallenVessel", 158 },
			{ "sector-erekir-10", 10, "onset", 158 },
			{ "plain", -1, "", 158 },
			{ "sector-serpulo-1-backup", 1, "", 158 },
		}
		local function planetOf(file: { any }): any
			return planets[if string.find(file[1], "erekir") ~= nil then 2 else 1]
		end
		local function infoKey(planet: any, id: number): string
			return `{planet.name}-s-{id}-info`
		end
		for _, planet in planets do
			for _, sector in planet.sectors do
				sector.save = nil
				sector.info = SectorInfo.new()
				Core.settings:remove(infoKey(planet, sector.id))
			end
		end
		Vars.logic:reset()
		for _, file in files do
			savefiles.scene(5)
			Vars.state.rules.sector = if file[2] == -1 then nil else planetOf(file).sectors:get(file[2])
			local tagged = savefiles.tagged(savefiles.write(), { sectorPreset = file[3], build = tostring(file[4]) })
			folder:child(file[1] .. ".msav"):writeBytes(Zlib.deflate(tagged), false)
		end
		for _, file in files do
			if file[2] ~= -1 then
				local info = SectorInfo.new()
				info.wave = 1000 + file[2]
				Core.settings:putJson(infoKey(planetOf(file), file[2]), info)
			end
		end
		folder:child("text.msav"):writeString("not a save")
		Vars.logic:reset()
		Core.settings:put("save-sector-serpulo-50-name", "mine")
		Core.settings:put("last-sector-save", "mine")
		Vars.hadSerpuloRemaps = false
		local again = Saves.new()
		Vars.control.saves = again
		client("loaded all", function()
			again:load()
			return `{again:getSaveSlots().size} {Vars.hadSerpuloRemaps} {(again:getLastSector() :: any).file:name()} {names()}`
		end)
		local sorted = {}
		for i, slot in again:getSaveSlots() do
			sorted[i + 1] = slot
		end
		table.sort(sorted, function(a: any, b: any): boolean
			return a.file:name() < b.file:name()
		end)
		for _, slot in sorted do
			client(`slot {slot.file:name()}`, function()
				return slotText(slot)
			end)
		end
		for _, planet in planets do
			for _, sector in planet.sectors do
				local key = infoKey(planet, sector.id)
				if sector.save == nil and sector.info.wave == 1 and not Core.settings:has(key) then
					continue
				end
				client(`sector {planet.name} {sector.id}`, function()
					local kept = if Core.settings:has(key)
						then Core.settings:getJson(key, SectorInfo :: any, SectorInfo.new).wave
						else -1
					return `{if sector.save == nil then "null" else sector.save.file:name()} {sector.info.wave} {kept}`
				end)
			end
		end
		client("loaded all again", function()
			again:load()
			return `{again:getSaveSlots().size} {names()}`
		end)
		finish()

		Time.delta = delta
		for i, planet in planets do
			planet.generator.beforeSaveWrite, planet.generator.onSectorCaptured = drawn[i][1], drawn[i][2]
			for _, sector in planet.sectors do
				sector.save = nil
				sector.info = SectorInfo.new()
			end
			planet:getStats().playtime = 0
		end
		assert.equal(Vars.headless, true)
	end,
})
