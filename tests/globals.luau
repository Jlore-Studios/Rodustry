--!strict
-- Rodustry: original file (GPL-3.0).
-- The port's globals that specs of one process share: the fields of Vars and Core, Events' listeners, the length of a
-- frame (Time.delta, and the provider updateGlobal() takes it from), the date (Time.setMillis), the entities in Groups, and the statics of other
-- modules that have leaked from one spec into another (STATICS: add the next one there). The runner (tests/run.luau) compares them before
-- and after each spec, and tests/keep.luau puts them back after a test.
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

local Core = require("../src/core/arc/Core")
local EventType = require("../src/core/game/EventType")
local GroupDefs = require("../src/core/entities/GroupDefs")
local Groups = require("../src/core/gen/Groups")
local Lightning = require("../src/core/entities/Lightning")
local PathClock = require("../src/core/ai/PathClock")
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local Time = require("../src/core/arc/util/Time")
local Vars = require("../src/core/Vars")

export type Snapshot = {
	fields: { [string]: { [string]: any } },
	entries: { Entry },
	delta: number,
	provider: () -> number,
	date: number,
	statics: { any },
	-- how many entities each group holds
	groups: { [string]: number },
}

local globals = {}

local MODULES: { [string]: any } = { Core = Core, Vars = Vars }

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
	{ name = "PathClock.maxSteps", module = PathClock, field = "maxSteps" },
}

local mayChange: { [string]: boolean } = {}
for _, field in globals.MADE_BY_INIT do
	mayChange[`Vars.{field}`] = true
end
-- Made once the content is initialized, and dropped by Vars.init().
mayChange["Vars.emptyTile"] = true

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

function globals.snapshot(): Snapshot
	local fields = {}
	for name, module in MODULES do
		fields[name] = table.clone(module)
	end
	local statics = {}
	for i, static in STATICS do
		statics[i] = static.module[static.field]
	end
	return {
		fields = fields,
		entries = table.clone(entries),
		delta = Time.delta,
		provider = provider,
		date = dateMoved,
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

-- Puts back what a spec has no other way to: the listeners, in their order, with those that stay after them, the length
-- of a frame, the date and the statics. The groups are emptied if one holds more than it did.
function globals.restoreHidden(before: Snapshot)
	setDeltaProvider(before.provider)
	Time.delta = before.delta
	if dateMoved ~= before.date then
		setMillis(Time.millis() + before.date - dateMoved)
	end
	for i, static in STATICS do
		static.module[static.field] = before.statics[i]
	end
	for name, size in groupSizes() do
		if size > before.groups[name] then
			Groups.clear()
			break
		end
	end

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
	for name, module in MODULES do
		local was = before.fields[name]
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
	globals.restoreHidden(before)
end

return globals
