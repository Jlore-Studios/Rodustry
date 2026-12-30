--!strict
-- Rodustry: original file (GPL-3.0).
-- How a client's frames are counted by what it shows, and what it tells its server of them (docs/API.md, "How it runs for your players").
-- Both ends use this: roblox/client/FrameReport counts and sends, and roblox/server/FrameReport reads what comes.
--
--   local counter = FrameReport.new()
--   counter:frame(slot, ms, ours, render, gpu, units, buildings)   one frame, all times in milliseconds. It makes no garbage
--   counter:slot(state, dialog, units)                               where a frame of this state counts, by the places in the lists below
--   counter:visit(state, dialog, ms)                                 whether a state was left just now that was bad
--   counter:write(machine)                                           the bytes of a report, or nil if nothing is worth one. What it says begins anew
--   FrameReport.read(data, most)                                     the report of these bytes, or nil if they are none that a client writes
--
-- Of the lengths of a state's frames there is a histogram, whose steps are 2 in 100 wide, so a report costs the same after a
-- minute and after an hour. What is said of a machine and of a world is said in steps, so that no player can be told from another by it, and
-- there is a small number of different reports that a server can be told of.
local FrameReport = {}
FrameReport.__index = FrameReport

-- What a client shows. LOADING: until the game is up. CHANGE: a loading screen stands. MENU: the main menu. BACKDROP: a world behind a
-- menu of the place's own. WATCHING: a world of which this player is no part. FIGHT: a world with an enemy's unit on the screen. WORLD: any other.
FrameReport.STATES = table.freeze({ "loading", "change", "menu", "backdrop", "watching", "world", "fight" })
FrameReport.LOADING, FrameReport.CHANGE, FrameReport.MENU, FrameReport.BACKDROP = 1, 2, 3, 4
FrameReport.WATCHING, FrameReport.WORLD, FrameReport.FIGHT = 5, 6, 7

-- What can be open over the menu or a world: the fields of upstream's UI that have it. OTHER: a dialog that has no field there, as a question has.
FrameReport.DIALOGS = table.freeze({
	"other",
	"about",
	"admins",
	"bans",
	"campaignComplete",
	"campaignRules",
	"content",
	"controls",
	"custom",
	"database",
	"editor",
	"effects",
	"fullText",
	"host",
	"join",
	"language",
	"load",
	"logic",
	"maps",
	"minimapfrag",
	"mods",
	"paused",
	"picker",
	"planet",
	"research",
	"restart",
	"schematics",
	"settings",
	"traces",
})
FrameReport.OTHER = 1

FrameReport.INPUTS = table.freeze({ "touch", "mouse", "gamepad" })
FrameReport.DISPLAYS = table.freeze({ "small", "medium", "large" })

-- The steps: a number is said as the largest of these that it reaches. The screen's is its shorter side.
FrameReport.UNITS = table.freeze({ 0, 1, 10, 25, 50, 100, 200, 400 })
FrameReport.BUILDINGS = table.freeze({ 0, 1, 50, 100, 250, 500, 1000, 2000 })
FrameReport.SCREENS = table.freeze({ 0, 360, 480, 720, 900, 1080, 1440, 2160 })
FrameReport.MEMORY = table.freeze({ 0, 500, 1000, 1500, 2000, 3000, 4000, 6000 })
-- Roblox's levels of quality, and 0 where Roblox chooses.
FrameReport.QUALITIES = 10

-- How many states a report has at most: those that lasted longest. The others wait for the next one.
FrameReport.MOST = 12
-- One that lasted less, in milliseconds, waits too, unless a frame of it was long.
FrameReport.LEAST = 1000
-- The longest frame that counts, in milliseconds. A longer one is a device that slept.
FrameReport.LONGEST = 10000
-- A state was bad if it stood for so many milliseconds, and had fewer frames a second than this, or a frame longer than HANGS.
FrameReport.STOOD, FrameReport.SLOW, FrameReport.HANGS = 2000, 30, 500

-- The histogram: how many steps are between a length and twice as much, and how many there are, from 1 ms.
local STEPS, COUNTS = 32, 32 * 14

local VERSION = 1
local HEAD, ENTRY = 7, 52
-- What a mean is that nobody could measure.
local NONE = 0xFFFFFFFF

export type Slot = {
	state: number,
	dialog: number,
	units: number,
	frames: number,
	-- Sums, in milliseconds.
	length: number,
	script: number,
	render: number,
	gpu: number,
	-- Of how many frames Roblox said the last two.
	rendered: number,
	gpus: number,
	worst: number,
	over33: number,
	over100: number,
	over500: number,
	-- Sums over the frames.
	unitsSeen: number,
	buildingsSeen: number,
	counts: buffer,
}

-- What a device is, by the places in the lists above and steps from 1. 0: it isn't known. quality: -1 then.
export type Machine = { input: number, display: number, screen: number, quality: number, memory: number }

-- What a report says of a state (docs/API.md).
export type State = {
	state: string,
	dialog: string?,
	units: number?,
	buildings: number?,
	seconds: number,
	frames: number,
	middle: number,
	p95: number,
	p99: number,
	worst: number,
	over33: number,
	over100: number,
	over500: number,
	script: number,
	renderCpu: number?,
	renderGpu: number?,
}

export type Report = {
	input: string?,
	display: string?,
	screen: number?,
	quality: number?,
	memory: number?,
	seconds: number,
	states: { State },
}

export type FrameReport = typeof(setmetatable(
	{} :: {
		slots: { [number]: Slot },
		-- The state that stands, by one number, for how long, and how many frames and whether one was long.
		stands: number,
		stood: number,
		stoodFrames: number,
		hung: boolean,
	},
	FrameReport
))

function FrameReport.new(): FrameReport
	return setmetatable({ slots = {}, stands = 0, stood = 0, stoodFrames = 0, hung = false }, FrameReport)
end

-- Which of these steps a number has reached, from 1.
function FrameReport.step(steps: { number }, value: number): number
	local at = 1
	for i = 2, #steps do
		if value >= steps[i] then
			at = i
		end
	end
	return at
end

-- Whether a world is on the screen in this state, so that there are units and buildings to speak of.
local function hasWorld(state: number): boolean
	return state >= FrameReport.BACKDROP
end

-- Where the frames of a state count. dialog is 0 without one, and units how many are on the screen. In a world without a dialog each step of the
-- units is counted by itself.
function FrameReport.slot(self: FrameReport, state: number, dialog: number, units: number): Slot
	local step = if dialog == 0 and hasWorld(state) then FrameReport.step(FrameReport.UNITS, units) else 0
	local key = (state * 64 + dialog) * 16 + step
	local slot = self.slots[key]
	if slot == nil then
		slot = {
			state = state,
			dialog = dialog,
			units = step,
			frames = 0,
			length = 0,
			script = 0,
			render = 0,
			gpu = 0,
			rendered = 0,
			gpus = 0,
			worst = 0,
			over33 = 0,
			over100 = 0,
			over500 = 0,
			unitsSeen = 0,
			buildingsSeen = 0,
			counts = buffer.create(COUNTS * 4),
		}
		self.slots[key] = slot
	end
	return slot
end

-- Counts a frame. ours: what of it was our own. render, gpu: what Roblox says that drawing took, 0 if it says nothing.
function FrameReport.frame(
	_self: FrameReport,
	slot: Slot,
	ms: number,
	ours: number,
	render: number,
	gpu: number,
	units: number,
	buildings: number
)
	slot.frames += 1
	slot.length += ms
	slot.script += ours
	if render > 0 then
		slot.render += render
		slot.rendered += 1
	end
	if gpu > 0 then
		slot.gpu += gpu
		slot.gpus += 1
	end
	if ms > slot.worst then
		slot.worst = ms
	end
	if ms > 33 then
		slot.over33 += 1
		if ms > 100 then
			slot.over100 += 1
			if ms > 500 then
				slot.over500 += 1
			end
		end
	end
	slot.unitsSeen += units
	slot.buildingsSeen += buildings
	local at = if ms > 1 then math.min(math.log(ms, 2) * STEPS // 1, COUNTS - 1) * 4 else 0
	buffer.writeu32(slot.counts, at, buffer.readu32(slot.counts, at) + 1)
end

-- A frame of this state. Whether another one was left with it that was bad. That the game loads slowly is no news: the state after it says so too.
function FrameReport.visit(self: FrameReport, state: number, dialog: number, ms: number): boolean
	local stands = state * 64 + dialog
	local bad = false
	if stands ~= self.stands then
		bad = self.stands // 64 > FrameReport.LOADING
			and self.stood >= FrameReport.STOOD
			and (self.hung or self.stoodFrames * 1000 < self.stood * FrameReport.SLOW)
		self.stands, self.stood, self.stoodFrames, self.hung = stands, 0, 0, false
	end
	self.stood += ms
	self.stoodFrames += 1
	self.hung = self.hung or ms > FrameReport.HANGS
	return bad
end

-- The length that a share of the frames is within, in milliseconds.
local function within(slot: Slot, share: number): number
	local rank = math.max(math.ceil(share * slot.frames), 1)
	local before = 0
	for i = 0, COUNTS - 1 do
		local count = buffer.readu32(slot.counts, i * 4)
		if before + count >= rank then
			return math.min(2 ^ ((i + (rank - before - 0.5) / count) / STEPS), slot.worst)
		end
		before += count
	end
	return slot.worst
end

-- A state's numbers for a person to read, in one line.
function FrameReport.line(slot: Slot): string
	local name = FrameReport.STATES[slot.state]
	if slot.dialog > 0 then
		name ..= ` + {FrameReport.DIALOGS[slot.dialog]}`
	end
	local frames = slot.frames
	if frames == 0 then
		return name
	end
	if hasWorld(slot.state) then
		name ..= string.format(
			" (%d units, %d buildings)",
			math.round(slot.unitsSeen / frames),
			math.round(slot.buildingsSeen / frames)
		)
	end
	return string.format(
		"%s | %.1f fps, ms: middle %.1f, 95 in 100 %.1f, 99 %.1f, worst %.0f | over 33: %d, 100: %d, 500: %d | script %.1f, render %.1f, gpu %.1f",
		name,
		frames * 1000 / slot.length,
		within(slot, 0.5),
		within(slot, 0.95),
		within(slot, 0.99),
		slot.worst,
		slot.over33,
		slot.over100,
		slot.over500,
		slot.script / frames,
		slot.render / math.max(slot.rendered, 1),
		slot.gpu / math.max(slot.gpus, 1)
	)
end

local function begins(slot: Slot)
	slot.frames, slot.length, slot.script, slot.render, slot.gpu = 0, 0, 0, 0, 0
	slot.rendered, slot.gpus, slot.worst = 0, 0, 0
	slot.over33, slot.over100, slot.over500 = 0, 0, 0
	slot.unitsSeen, slot.buildingsSeen = 0, 0
	buffer.fill(slot.counts, 0, 0)
end

-- In tenths, as all lengths go.
local function tenths(value: number): number
	return math.round(value * 10)
end

function FrameReport.write(self: FrameReport, machine: Machine): buffer?
	local told: { Slot } = {}
	for _, slot in self.slots do
		if slot.frames > 0 and (slot.length >= FrameReport.LEAST or slot.over100 > 0) then
			table.insert(told, slot)
		end
	end
	if #told == 0 then
		return nil
	end
	table.sort(told, function(a, b)
		if a.length ~= b.length then
			return a.length > b.length
		elseif a.state ~= b.state then
			return a.state < b.state
		elseif a.dialog ~= b.dialog then
			return a.dialog < b.dialog
		end
		return a.units < b.units
	end)
	local count = math.min(#told, FrameReport.MOST)
	local out = buffer.create(HEAD + count * ENTRY)
	buffer.writeu8(out, 0, VERSION)
	buffer.writeu8(out, 1, machine.input)
	buffer.writeu8(out, 2, machine.display)
	buffer.writeu8(out, 3, machine.screen)
	buffer.writeu8(out, 4, machine.quality + 1)
	buffer.writeu8(out, 5, machine.memory)
	buffer.writeu8(out, 6, count)
	for i = 1, count do
		local slot = told[i]
		local at, frames = HEAD + (i - 1) * ENTRY, slot.frames
		local units, buildings = slot.units, 0
		if hasWorld(slot.state) then
			units = if units > 0 then units else FrameReport.step(FrameReport.UNITS, slot.unitsSeen / frames)
			buildings = FrameReport.step(FrameReport.BUILDINGS, slot.buildingsSeen / frames)
		end
		buffer.writeu8(out, at, slot.state)
		buffer.writeu8(out, at + 1, slot.dialog)
		buffer.writeu8(out, at + 2, units)
		buffer.writeu8(out, at + 3, buildings)
		for place, value in
			{
				math.max(tenths(slot.length / 1000), 1),
				frames,
				slot.over33,
				slot.over100,
				slot.over500,
				tenths(within(slot, 0.5)),
				tenths(within(slot, 0.95)),
				tenths(within(slot, 0.99)),
				tenths(slot.worst),
				tenths(slot.script / frames),
				if slot.rendered > 0 then tenths(slot.render / slot.rendered) else NONE,
				if slot.gpus > 0 then tenths(slot.gpu / slot.gpus) else NONE,
			}
		do
			buffer.writeu32(out, at + place * 4, value)
		end
		begins(slot)
	end
	return out
end

-- What a client sends may be anything. So whatever isn't as write() has it is no report: another length, a name or a step that there isn't, a state twice,
-- numbers that can't be of the same frames, or more seconds than `most`.
function FrameReport.read(data: buffer, most: number): Report?
	local size = buffer.len(data)
	if size < HEAD + ENTRY or buffer.readu8(data, 0) ~= VERSION then
		return nil
	end
	local input, display, screen = buffer.readu8(data, 1), buffer.readu8(data, 2), buffer.readu8(data, 3)
	local quality, memory, count = buffer.readu8(data, 4) - 1, buffer.readu8(data, 5), buffer.readu8(data, 6)
	if
		count > FrameReport.MOST
		or size ~= HEAD + count * ENTRY
		or input > #FrameReport.INPUTS
		or display > #FrameReport.DISPLAYS
		or screen > #FrameReport.SCREENS
		or quality > FrameReport.QUALITIES
		or memory > #FrameReport.MEMORY
	then
		return nil
	end
	local states: { State }, known: { [number]: boolean } = {}, {}
	local all = 0
	for i = 1, count do
		local at = HEAD + (i - 1) * ENTRY
		local state, dialog = buffer.readu8(data, at), buffer.readu8(data, at + 1)
		local units, buildings = buffer.readu8(data, at + 2), buffer.readu8(data, at + 3)
		local function number(place: number): number
			return buffer.readu32(data, at + place * 4)
		end
		local world = hasWorld(state)
		if
			state < 1
			or state > #FrameReport.STATES
			or dialog > #FrameReport.DIALOGS
			-- Over a loading screen, a backdrop and a fight there is none.
			or (dialog > 0 and state ~= FrameReport.MENU and state ~= FrameReport.WATCHING and state ~= FrameReport.WORLD)
			or units > #FrameReport.UNITS
			or buildings > #FrameReport.BUILDINGS
			or world ~= (units > 0)
			or world ~= (buildings > 0)
		then
			return nil
		end
		local key = (state * 64 + dialog) * 16 + if dialog == 0 then units else 0
		local seconds, frames = number(1), number(2)
		local over33, over100, over500 = number(3), number(4), number(5)
		local middle, p95, p99, worst = number(6), number(7), number(8), number(9)
		local ours, render, gpu = number(10), number(11), number(12)
		all += seconds
		if
			known[key]
			or seconds == 0
			or frames == 0
			-- No screen has a thousand frames a second, and none of these is longer than the longest.
			or frames > (seconds + 1) * 100
			or seconds * 1000 > (worst + 1) * frames + 1000
			or over33 > frames
			or over100 > over33
			or over500 > over100
			or middle > p95
			or p95 > p99
			or p99 > worst
			or worst > FrameReport.LONGEST * 10
			or worst > (seconds + 1) * 1000
			or ours > worst
			or (render ~= NONE and render > FrameReport.LONGEST * 10)
			or (gpu ~= NONE and gpu > FrameReport.LONGEST * 10)
		then
			return nil
		end
		known[key] = true
		states[i] = table.freeze({
			state = FrameReport.STATES[state],
			dialog = if dialog > 0 then FrameReport.DIALOGS[dialog] else nil,
			units = if world then FrameReport.UNITS[units] else nil,
			buildings = if world then FrameReport.BUILDINGS[buildings] else nil,
			seconds = seconds / 10,
			frames = frames,
			middle = middle / 10,
			p95 = p95 / 10,
			p99 = p99 / 10,
			worst = worst / 10,
			over33 = over33,
			over100 = over100,
			over500 = over500,
			script = ours / 10,
			renderCpu = if render ~= NONE then render / 10 else nil,
			renderGpu = if gpu ~= NONE then gpu / 10 else nil,
		})
	end
	if all > most * 10 then
		return nil
	end
	return {
		input = FrameReport.INPUTS[input],
		display = FrameReport.DISPLAYS[display],
		screen = FrameReport.SCREENS[screen],
		quality = if quality >= 0 then quality else nil,
		memory = FrameReport.MEMORY[memory],
		seconds = all / 10,
		states = table.freeze(states) :: any,
	}
end

return FrameReport
