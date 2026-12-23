--!strict
-- Rodustry: original file (GPL-3.0).
-- The port's globals that specs of one process share: the fields of Vars and Core, Events' listeners, and the length of
-- a frame (Time.delta, and the provider updateGlobal() takes it from). The runner (tests/run.luau) compares them before
-- and after each spec, and tests/keep.luau puts them back after a test.
--
-- Two things may stay behind. They are not a spec's own:
-- - The fields Vars.init() makes (MADE_BY_INIT), and the listeners it adds. A spec that needs them calls it.
-- - The listeners a module of src/ adds as it loads. It loads once, so nothing would add them again.
--
-- Events keeps its listeners to itself, and Time its provider, so this wraps their functions and notes what they do.
local Core = require("../src/core/arc/Core")
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Time = require("../src/core/arc/util/Time")
local Vars = require("../src/core/Vars")

type Listener = (any) -> ()
type Entry = { class: any, listener: Listener, stays: boolean, from: string }
export type Snapshot = {
	fields: { [string]: { [string]: any } },
	entries: { Entry },
	delta: number,
	provider: () -> number,
}

local globals = {}

local MODULES: { [string]: any } = { Core = Core, Vars = Vars }

globals.MADE_BY_INIT = {
	"assetCache",
	"assetCacheDirectory",
	"asyncCore",
	"avoidance",
	"content",
	"logicVars",
	"state",
	"unitPhysics",
	"waves",
}

local mayChange: { [string]: boolean } = {}
for _, field in globals.MADE_BY_INIT do
	mayChange[`Vars.{field}`] = true
end

local entries: { Entry } = {}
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

function events.remove(class: any, listener: Listener): boolean
	for i, entry in entries do
		if rawequal(entry.class, class) and entry.listener == listener then
			table.remove(entries, i)
			break
		end
	end
	return rawRemove(class, listener)
end

function events.clear()
	table.clear(entries)
	rawClear()
end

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

local function eventName(class: any): string
	for name, value in EventType :: any do
		if rawequal(value, class) then
			return name
		end
	end
	return if type(class) == "table" and type(class.name) == "string" then `Trigger.{class.name}` else tostring(class)
end

function globals.snapshot(): Snapshot
	local fields = {}
	for name, module in MODULES do
		fields[name] = table.clone(module)
	end
	return { fields = fields, entries = table.clone(entries), delta = Time.delta, provider = provider }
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

-- Puts back what no module's field holds: the listeners, in their order, with those that stay after them, and the length
-- of a frame.
function globals.restoreHidden(before: Snapshot)
	setDeltaProvider(before.provider)
	Time.delta = before.delta

	local had: { [Entry]: boolean } = {}
	for _, entry in before.entries do
		had[entry] = true
	end
	local want = table.clone(before.entries)
	for _, entry in entries do
		if entry.stays and not had[entry] then
			table.insert(want, entry)
		end
	end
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
