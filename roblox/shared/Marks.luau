--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the seconds of a start go, on a server and on a client: from the first line of a script until a player plays. Off unless somebody asks: with the
-- attribute RodustryMarks of ReplicatedStorage it says each step in the log, those that were before it too, so it can be set at any time.
--
--   Marks.say("the modules are there")         the step that ends here, after what was said last
--   Marks.say("sounds", 0.02)                  the same, but one that took less is a part of the next
--   Marks.away("frames") ... Marks.back()      in between the script waits: for Roblox's next frame, or for "server" or "roblox". "pictures" are
--                                              no wait, but the loading screen's, which come between all other steps
--   Marks.since(at, "the first script")         before all others: one that was at that os.clock(), and Roblox was waited for since
--   Marks.listen()                             says them once somebody asks
--   Marks.lines()                              the same as text
--
-- A line has the time since the first mark and since the last one, how much of that was the script's own work, what it waited for and how often, and
-- the clock that a server and its clients share (GetServerTimeNow), by which the lines of both can be laid beside each other:
--
--   [start] client   3.41  +0.62  own 0.20  frames 0.38 (11)  server 0.04 (1)  @7312.52  the modules are there
--
-- One thread is looked at, the one that loads. What runs beside it counts as what it waited for.
local Marks = {}

Marks.ATTRIBUTE = "RodustryMarks"
-- A server goes on for hours.
Marks.MOST = 150

type Mark = {
	what: string,
	at: number,
	took: number,
	own: number,
	waits: { [string]: number },
	times: { [string]: number },
}

local KINDS = table.freeze({ "frames", "server", "roblox", "pictures" })

local marks: { Mark } = {}
-- When the first mark was, and the last one, and since when the script works or waits, and for what it does.
local first: number?, last, since = nil, 0, 0
local own, waits, times = 0, {} :: { [string]: number }, {} :: { [string]: number }
local waiting: string? = nil
local side, said, listening = "", 0, false
-- What the shared clock is ahead of this one.
local ahead = 0

local function line(mark: Mark): string
	local out = string.format("[start] %s %6.2f  +%.2f  own %.2f", side, mark.at, mark.took, mark.own)
	for _, kind in KINDS do
		if mark.times[kind] ~= nil then
			out ..= string.format("  %s %.2f (%d)", kind, mark.waits[kind], mark.times[kind])
		end
	end
	return `{out}  @{string.format("%.2f", ((first or 0) + mark.at + ahead) % 10000)}  {mark.what}`
end

local function tell()
	if not listening or game:GetService("ReplicatedStorage"):GetAttribute(Marks.ATTRIBUTE) ~= true then
		return
	end
	ahead = workspace:GetServerTimeNow() - os.clock()
	side = if game:GetService("RunService"):IsServer() then "server" else "client"
	while said < #marks do
		said += 1
		print(line(marks[said]))
	end
end

-- What went by since is the script's own, or a wait's.
local function count(now: number)
	local kind = waiting
	if kind == nil then
		own += now - since
	else
		waits[kind] = (waits[kind] or 0) + (now - since)
	end
	since = now
end

function Marks.away(kind: string)
	if first == nil or waiting ~= nil then
		return
	end
	count(os.clock())
	waiting = kind
	times[kind] = (times[kind] or 0) + 1
end

function Marks.back()
	if waiting ~= nil then
		count(os.clock())
		waiting = nil
	end
end

function Marks.say(what: string, least: number?)
	if #marks >= Marks.MOST then
		return
	end
	local now = os.clock()
	if first == nil then
		first, last, since = now, now, now
	elseif least ~= nil and now - last < least then
		return
	end
	count(now)
	table.insert(marks, {
		what = what,
		at = now - (first :: number),
		took = now - last,
		own = own,
		waits = waits,
		times = times,
	})
	last, own, waits, times = now, 0, {}, {}
	tell()
end

function Marks.since(at: number, what: string)
	if first ~= nil then
		return
	end
	first, last, since = at, at, at
	table.insert(marks, { what = what, at = 0, took = 0, own = 0, waits = {}, times = {} })
	waiting, times.roblox = "roblox", 1
	Marks.back()
end

function Marks.listen()
	if listening then
		return
	end
	listening = true
	game:GetService("ReplicatedStorage"):GetAttributeChangedSignal(Marks.ATTRIBUTE):Connect(tell)
	tell()
end

function Marks.lines(): { string }
	local out = {}
	for i, mark in marks do
		out[i] = line(mark)
	end
	return out
end

return Marks
