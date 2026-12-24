--!strict
-- Rodustry: original file (GPL-3.0).
-- The port's globals that specs of one process share: the fields of Vars and Core, Events' listeners, the length of a
-- frame (Time.delta, and the provider updateGlobal() takes it from), the date (Time.setMillis), the entities in Groups,
-- the sounds, music, fonts, icons and styles that are loaded (LOADED), the identity hashes (Obj.resetIdentities), and the
-- statics of other modules that have leaked from one spec into another (STATICS: add the next one there). The runner
-- (tests/run.luau) compares them before and after each spec, and tests/keep.luau puts them back after a test.
--
-- Two things may stay behind. They are not a spec's own:
-- - The fields Vars.init() makes (MADE_BY_INIT), and the listeners it adds. A spec that needs them calls it.
-- - The listeners a module of src/ adds as it loads. It loads once, so nothing would add them again.
--
-- Events keeps its listeners to itself, and Time its provider, so this wraps their functions and notes what they do.
-- Events is first: what the other modules listen for as they load is noted too.
local Events = require("../src/core/arc/Events")

type Listener = (any) -> ()
type Entry = { class: any, listener: Listener, stays: boolean, from: string }

local entries: { Entry } = {}
-- Those of the ones that stay which a spec's Events.clear() took. They come back after it.
local cleared: { Entry } = {}
local events = Events :: any
local rawOn, rawRemove, rawClear = events.on, events.remove, events.clear

-- Whether what is running now is a module of src/ loading, or Vars.init(), and the line that called Events.
local function caller(): (boolean, string)
	local from = "?"
	local level = 3
	while true do
		local file, name, line, params, varargs = debug.info(level, "snla")
		if file == nil then
			return false, from
		end
		-- Windows names a module with backslashes.
		file = string.gsub(file, "\\", "/")
		local path = string.match(file, "(src/[^/].*)$") or string.match(file, "(tests/.*)$") or file
		if level == 3 then
			from = `{path}:{line}`
		end
		-- A module's body is the one kind of function without a name or parameters that takes varargs.
		local body = name == "" and params == 0 and varargs
		if string.sub(path, 1, 4) == "src/" and (body or (name == "init" and path == "src/core/Vars")) then
			return true, from
		end
		level += 1
	end
end

function events.on(class: any, listener: Listener)
	local stays, from = caller()
	table.insert(entries, { class = class, listener = listener, stays = stays, from = from })
	rawOn(class, listener)
end

-- A module's own, whoever loads it.
local rawOnStatic = events.onStatic
function events.onStatic(class: any, listener: Listener)
	local _, from = caller()
	table.insert(entries, { class = class, listener = listener, stays = true, from = from })
	rawOnStatic(class, listener)
end

function events.run(trigger: any, listener: () -> ())
	local stays, from = caller()
	local function heard(_: any)
		listener()
	end
	table.insert(entries, { class = trigger, listener = heard, stays = stays, from = from })
	rawOn(trigger, heard)
end

local function forget(list: { Entry }, class: any, listener: Listener)
	for i, entry in list do
		if rawequal(entry.class, class) and entry.listener == listener then
			table.remove(list, i)
			break
		end
	end
end

function events.remove(class: any, listener: Listener): boolean
	forget(entries, class, listener)
	forget(cleared, class, listener)
	return rawRemove(class, listener)
end

function events.clear()
	for _, entry in entries do
		if entry.stays then
			table.insert(cleared, entry)
		end
	end
	table.clear(entries)
	rawClear()
end

local BaseShield = require("../src/core/world/blocks/defense/BaseShield") :: any
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw") :: any
local EventType = require("../src/core/game/EventType")
local FileSystem = require("../src/core/java/FileSystem")
local Fonts = require("../src/core/ui/Fonts")
local ColorMapper = require("../src/core/world/ColorMapper")
local Colors = require("../src/core/arc/graphics/Colors")
local ClickListener = require("../src/core/arc/scene/event/ClickListener") :: any
local Dialog = require("../src/core/arc/scene/ui/Dialog") :: any
local GroupDefs = require("../src/core/entities/GroupDefs")
local Groups = require("../src/core/gen/Groups")
local Icon = require("../src/core/gen/Icon")
local Lightning = require("../src/core/entities/Lightning")
local Locale = require("../src/core/java/Locale")
local Musics = require("../src/core/gen/Musics")
local Obj = require("../src/core/java/Obj")
local PathClock = require("../src/core/ai/PathClock")
local PerfCounter = require("../src/core/core/PerfCounter") :: any
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local Rect = require("../src/core/arc/math/geom/Rect")
local RegenProjector = require("../src/core/world/blocks/defense/RegenProjector") :: any
local Sounds = require("../src/core/gen/Sounds")
local Stat = require("../src/core/world/meta/Stat") :: any
local StatCat = require("../src/core/world/meta/StatCat") :: any
local Styles = require("../src/core/ui/Styles")
local Team = require("../src/core/game/Team")
local Tex = require("../src/core/gen/Tex")
local Time = require("../src/core/arc/util/Time")
local Timer = require("../src/core/arc/util/Timer")
local Tooltips = (require("../src/core/arc/scene/ui/Tooltip") :: any).Tooltips
local Vars = require("../src/core/Vars")
local WindowedMean = require("../src/core/arc/math/WindowedMean")

-- One of the maps of what is loaded: the map, its fields, and its arrays of keys and values.
type MapState = { name: string, map: any, fields: { [string]: any }, keys: { any }, values: { any } }

export type Snapshot = {
	fields: { [string]: { [string]: any } },
	maps: { MapState },
	entries: { Entry },
	delta: number,
	provider: () -> number,
	date: number,
	-- Obj's identity hashes, and the last one given
	identities: any,
	identity: number,
	statics: { any },
	-- how many entities each group holds
	groups: { [string]: number },
}

local globals = {}

-- What a game with sound and a screen loads into these stays for the next spec, as if it had loaded them. Their fields
-- are watched as Core's and Vars' are, and the maps they keep by what is in them.
local LOADED: { [string]: any } =
	{ Fonts = Fonts, Icon = Icon, Musics = Musics, Sounds = Sounds, Styles = Styles, Tex = Tex }
local MODULES: { [string]: any } = table.clone(LOADED)
MODULES.Core, MODULES.Vars = Core, Vars

globals.MADE_BY_INIT = {
	"assetCache",
	"assetCacheDirectory",
	"asyncCore",
	"avoidance",
	"bases",
	"content",
	"customMapDirectory",
	"emptyMap",
	"logicVars",
	"mapPreviewDirectory",
	"maps",
	"saveDirectory",
	"serverCacheFile",
	"state",
	"unitPhysics",
	"waves",
}

local STATICS: { { name: string, module: any, field: string } } = {
	-- Each bolt of lightning is drawn from the next seed.
	{ name = "Lightning.lastSeed", module = Lightning, field = "lastSeed" },
	-- Each power node that joins a world raises it.
	{ name = "PowerNode.maxRange", module = PowerNode, field = "maxRange" },
	-- How many links the last count of them found.
	{ name = "PowerNode.returnInt", module = PowerNode, field = "returnInt" },
	-- A client's control takes it from its atlas.
	{ name = "Draw.sclField", module = Draw, field = "sclField" },
	{ name = "PathClock.maxSteps", module = PathClock, field = "maxSteps" },
	{ name = "PathClock.maxSearch", module = PathClock, field = "maxSearch" },
	-- The files of the host in use. A client's says itself which of the game's files there are.
	{ name = "FileSystem.current", module = FileSystem, field = "current" },
	-- The clock that a host gives the counters.
	{ name = "PerfCounter.nanos", module = PerfCounter, field = "nanos" },
}

-- The icon by which text shows a team, which Fonts gives it with the others.
for _, team in Team.baseTeams do
	table.insert(STATICS, { name = `Team.{team.name}.emoji`, module = team, field = "emoji" })
end

local mayChange: { [string]: boolean } = {}
for _, field in globals.MADE_BY_INIT do
	mayChange[`Vars.{field}`] = true
end
-- Made once the content is initialized, and dropped by Vars.init().
mayChange["Vars.emptyTile"] = true

-- How many categories and stats the game has.
local statCats, stats = StatCat.all.size, Stat.all.size

-- What a click runs until a game's UI says otherwise.
local clicked = ClickListener.clickedField

-- Time's own to begin with: a tick a frame.
local provider: () -> number = function()
	return 1
end
local rawSetDeltaProvider = Time.setDeltaProvider

local function setDeltaProvider(impl: () -> number)
	provider = impl
	rawSetDeltaProvider(impl)
end
(Time :: any).setDeltaProvider = setDeltaProvider

-- How far setMillis() has moved the date from where Time had it as it loaded, in milliseconds.
local dateMoved = 0
local rawSetMillis = Time.setMillis

local function setMillis(millis: number)
	dateMoved += millis - Time.millis()
	rawSetMillis(millis)
end
(Time :: any).setMillis = setMillis

local function eventName(class: any): string
	for name, value in EventType :: any do
		if rawequal(value, class) then
			return name
		end
	end
	return if type(class) == "table" and type(class.name) == "string" then `Trigger.{class.name}` else tostring(class)
end

local function groupSizes(): { [string]: number }
	local sizes = {}
	for _, def in GroupDefs.groups do
		sizes[def.name] = (Groups :: any)[def.name]:size()
	end
	return sizes
end

local function mapStates(): { MapState }
	local states: { MapState } = {}
	local function add(name: string, map: any)
		table.insert(states, {
			name = name,
			map = map,
			fields = table.clone(map),
			keys = table.clone(map.keyTable),
			values = table.clone(map.valueTable),
		})
	end
	add("Icon.icons", Icon.icons)
	for name, map in Fonts.maps() do
		add(`Fonts' {name}`, map)
	end
	for name, map in Sounds.maps() do
		add(`Sounds' {name}`, map)
	end
	return states
end

-- Whether a map holds other entries than it did. Where in its table each is doesn't matter: nothing iterates these.
local function mapChanged(state: MapState): boolean
	local map = state.map
	if map.size ~= state.fields.size or map.zeroValue ~= state.fields.zeroValue then
		return true
	end
	local keys, values = map.keyTable, map.valueTable
	local moved: { [any]: any } = {}
	for i, key in next, state.keys do
		if keys[i] ~= key or values[i] ~= state.values[i] then
			moved[key] = state.values[i]
		end
	end
	if next(moved) == nil then
		return false
	end
	-- 0 is an IntMap's empty key.
	for i, key in next, keys do
		if key ~= 0 and moved[key] ~= nil and values[i] == moved[key] then
			moved[key] = nil
		end
	end
	moved[0] = nil
	return next(moved) ~= nil
end

-- Before each spec: what any game or layout leaves otherwise, and a spec of its module reads as it is when it loads. Nobody
-- has done wrong by changing it. The clocks go on to a whole minute, since how a time rounds to milliseconds depends on
-- where it began.
function globals.fresh()
	Rect.tmp:set(0, 0, 0, 0)
	Rect.tmp2:set(0, 0, 0, 0)
	RegenProjector.lastUpdateFrameHi, RegenProjector.lastUpdateFrameLo = 4294967295, 4294967295
	BaseShield.paramBuild = nil
	for _, counter in PerfCounter.all do
		if counter.began or counter.lastUpdateFrame ~= -1 or counter.mean:getCount() > 0 then
			counter.lastUpdateFrame, counter.partValue, counter.began = -1, 0, false
			counter.valueRefreshTime, counter.refreshValue = 0, 0
			counter.mean = WindowedMean.new(120)
		end
	end
	Tooltips.forgetInstance()
	-- What a game that is gone was still to do a moment later (Time.runTask). Without an application there may be no timer yet.
	pcall(function()
		Timer.instance():clear()
	end)
	-- The dead entities that wait to be used again: the next Groups.update() does that, and each asks for random numbers.
	Groups.updatePooling()
	-- A category or a stat adds itself to these as it is made.
	StatCat.all:truncate(statCats)
	Stat.all:truncate(stats)
	-- What UI.init and Vars.loadSettings set for the game they start.
	Colors.reset()
	Dialog.setShowAction(nil)
	Dialog.setHideAction(nil)
	ClickListener.clickedField = clicked
	Locale.setDefault(Locale.ENGLISH)
	-- Draw remembers the layer apart from the batch it tells of it.
	local batch = Core.batch :: any
	Core.batch = { z = function() end } :: any
	Draw.zTransform()
	Draw.z(0)
	Draw.scl()
	Core.batch = batch
	-- The block colors that ContentLoader.loadColors gives: the blocks are another game's. load() empties the map, and
	-- without content it gets no further.
	local content = Vars.content
	Vars.content = nil :: any
	pcall(ColorMapper.load)
	Vars.content = content
	Time.nextMinute()
end

function globals.snapshot(): Snapshot
	local fields = {}
	for name, module in MODULES do
		fields[name] = table.clone(module)
	end
	local statics = {}
	for i, static in STATICS do
		statics[i] = static.module[static.field]
	end
	local identities, identity = Obj.identityState()
	return {
		fields = fields,
		maps = mapStates(),
		entries = table.clone(entries),
		delta = Time.delta,
		provider = provider,
		date = dateMoved,
		identities = identities,
		identity = identity,
		statics = statics,
		groups = groupSizes(),
	}
end

local function show(value: any): string
	return if type(value) == "table" or type(value) == "function" then `a {type(value)}` else tostring(value)
end

-- What differs from `before` and may not, sorted: "Vars.world is a table, and was nil". Listeners added at one line of
-- code are one line here.
function globals.changes(before: Snapshot): { string }
	local out: { string } = {}
	for name, module in MODULES do
		local was = before.fields[name]
		local function compare(field: string)
			local a, b = was[field], module[field]
			if not rawequal(a, b) and (a == a or b == b) and not mayChange[`{name}.{field}`] then
				table.insert(
					out,
					`{name}.{field} is {if show(a) == show(b) then "another one" else show(b)}, and was {show(a)}`
				)
			end
		end
		for field in was do
			compare(field)
		end
		for field in module do
			if was[field] == nil then
				compare(field)
			end
		end
	end

	if Time.delta ~= before.delta then
		table.insert(out, `Time.delta is {Time.delta}, and was {before.delta}`)
	end
	local step, stepWas = provider(), before.provider()
	if step ~= stepWas then
		table.insert(out, `Time's delta provider gives {step}, and gave {stepWas}`)
	end

	if dateMoved ~= before.date then
		table.insert(out, `Time's date is moved by {dateMoved - before.date} ms (Time.setMillis)`)
	end

	if not rawequal((Obj.identityState()), before.identities) then
		table.insert(out, "identity hashes have started from 1 again (Obj.resetIdentities)")
	end

	for _, state in before.maps do
		if mapChanged(state) then
			table.insert(out, `{state.name} holds {state.map.size}, and held {state.fields.size}`)
		end
	end

	for i, static in STATICS do
		local value = static.module[static.field]
		if value ~= before.statics[i] then
			table.insert(out, `{static.name} is {show(value)}, and was {show(before.statics[i])}`)
		end
	end
	for name, size in groupSizes() do
		if size ~= before.groups[name] then
			table.insert(out, `Groups.{name} holds {size}, and held {before.groups[name]}`)
		end
	end

	local seen: { [string]: boolean } = {}
	local function listener(entry: Entry, what: string)
		local line = `a listener of {eventName(entry.class)} is {what}, added at {entry.from}`
		if not seen[line] then
			seen[line] = true
			table.insert(out, line)
		end
	end
	local had: { [Entry]: boolean } = {}
	for _, entry in before.entries do
		had[entry] = true
	end
	for _, entry in entries do
		if had[entry] then
			had[entry] = nil
		elseif not entry.stays then
			listener(entry, "left")
		end
	end
	for entry in had do
		listener(entry, "gone")
	end
	table.sort(out)
	return out
end

local function putFields(name: string, module: any, was: { [string]: any })
	for field in table.clone(module) do
		if was[field] == nil and not mayChange[`{name}.{field}`] then
			module[field] = nil
		end
	end
	for field, value in was do
		if not mayChange[`{name}.{field}`] then
			module[field] = value
		end
	end
end

-- Empties the groups if one holds more than it did. Some entities need their world as they go, so this comes before
-- Vars.world is put back.
function globals.clearGroups(before: Snapshot)
	for name, size in groupSizes() do
		if size > before.groups[name] then
			Groups.clear()
			break
		end
	end
end

-- Puts back what a spec has no other way to: the listeners, in their order, with those that stay after them, the length
-- of a frame, the date, what is loaded and the statics. The groups are emptied if one holds more than it did.
function globals.restoreHidden(before: Snapshot)
	setDeltaProvider(before.provider)
	Time.delta = before.delta
	if dateMoved ~= before.date then
		setMillis(Time.millis() + before.date - dateMoved)
	end
	Obj.restoreIdentities(before.identities, before.identity)
	for name, module in LOADED do
		putFields(name, module, before.fields[name])
	end
	for _, state in before.maps do
		if mapChanged(state) then
			-- A field that was nil isn't in the clone. next, since a map iterates by its entries.
			for field in next, table.clone(state.map) do
				if state.fields[field] == nil then
					state.map[field] = nil
				end
			end
			for field, value in next, state.fields do
				state.map[field] = value
			end
			state.map.keyTable, state.map.valueTable = table.clone(state.keys), table.clone(state.values)
		end
	end
	for i, static in STATICS do
		static.module[static.field] = before.statics[i]
	end
	globals.clearGroups(before)

	local had: { [Entry]: boolean } = {}
	for _, entry in before.entries do
		had[entry] = true
	end
	local want = table.clone(before.entries)
	for _, list in { cleared, entries } do
		for _, entry in list do
			if entry.stays and not had[entry] then
				table.insert(want, entry)
			end
		end
	end
	table.clear(cleared)
	rawClear()
	for _, entry in want do
		rawOn(entry.class, entry.listener)
	end
	entries = want
end

-- Puts back everything changes() names.
function globals.restore(before: Snapshot)
	globals.clearGroups(before)
	for name, module in MODULES do
		putFields(name, module, before.fields[name])
	end
	globals.restoreHidden(before)
end

return globals
