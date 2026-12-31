--!strict
-- Rodustry: original file (GPL-3.0).
-- What the thousands of ambient sources of a large factory come to for whoever listens, for a tenth of what asking each of them does. SoundControl's
-- AudioThread asks this instead of its sources if a host has set AudioThread.CELL; without that nothing here runs, and all is upstream's.
--
--   local hums = Hums.new(CELL)
--   hums:add(source)
--   hums:pass(plays, make) -> { SoundData }      20 times a second: one for each sound that is heard
--
-- A source stands still, and what it says of itself (AmbientSource) rarely changes. So those of one sound in a square of CELL units are a group,
-- which remembers what they said:
--   - Each group is asked by turns, so that a pass asks some SHARES of those that are near, not far off and far off. With few there is a turn in
--     every pass, as upstream has it, and with many one in as many as TURNS says at most. No pass asks more than MOST: what is left over is first in the next.
--   - Those of a near group are each heard from where they are. A group farther off is heard from the middle of those that hum: by 1/d^2 that is
--     within some 3 percent, a quarter of a decibel.
--   - While nobody has moved and a group has said nothing new, it comes to what it came to before.
-- SoundControl's glide of a tenth of a second and more goes over all of it, as before.
local Core = require("../arc/Core")

local Hums = {}
Hums.__index = Hums

-- Up to how many cells from the listener a group is near, and not far off.
local NEAR, MIDDLE = 2.5, 8
-- Of those that are near, not far off and far off: how many a pass asks, and in how many passes each is asked at least once.
local SHARES, TURNS = table.freeze({ 64, 64, 32 }), table.freeze({ 5, 20, 60 })
-- How many sources a pass asks at most, but for the rest of a group, and how many new ones it takes in.
Hums.MOST, Hums.TAKES = 250, 500
-- For how many units of the listener's way what was found holds.
local STEP = 1
-- After how many passes all is added up anew, and not only what changed.
local WHOLE = 100
-- What is quieter hums for nobody: upstream's.
local LEAST = 0.00001

type Group = {
	kind: Kind,
	key: string,
	sources: { any },
	xs: { number },
	ys: { number },
	volumes: { number },
	-- In which pass it was last asked, and in which it is to be asked again: it is near, not far off or far off (1 to 3).
	asked: number,
	due: number,
	turn: number,
	-- How far off its middle is, squared.
	far: number,
	-- How many hum, all their volumes, and all their places.
	count: number,
	volume: number,
	x: number,
	y: number,
	-- What it comes to for the listener: upstream's total, totalVolume, sumX and sumY. No longer so while fresh is false.
	fresh: boolean,
	heard: number,
	loud: number,
	sumX: number,
	sumY: number,
}

-- A sound, its groups by their cells, how many sources hum, and all that they come to. stale: that is to be added up anew.
type Kind = {
	sound: any,
	byKey: { [string]: Group },
	data: any,
	count: number,
	stale: boolean,
	plays: boolean,
	-- Up to how far a group is near, and not far off, squared.
	near: number,
	middle: number,
	offset: number,
}

export type Hums = typeof(setmetatable(
	{} :: {
		cell: number,
		groups: { Group },
		kinds: { [any]: Kind },
		new: { any },
		passes: number,
		-- The group that the next pass begins with, and where the listener was.
		from: number,
		x: number,
		y: number,
		-- How many are near, not far off and far off, and every how many passes those are asked.
		counts: { number },
		turns: { number },
		out: { any },
	},
	Hums
))

function Hums.new(cell: number): Hums
	return setmetatable({
		cell = cell,
		groups = {} :: { Group },
		kinds = {} :: { [any]: Kind },
		new = {} :: { any },
		passes = 0,
		from = 1,
		x = math.huge,
		y = math.huge,
		counts = { 0, 0, 0 },
		turns = { 1, 1, 1 },
		out = {} :: { any },
	}, Hums)
end

function Hums.add(self: Hums, source: any)
	table.insert(self.new, source)
end

function Hums.size(self: Hums): number
	local out = #self.new
	for _, group in self.groups do
		out += #group.sources
	end
	return out
end

-- How far off a group is, and so how often it is asked.
local function locate(self: Hums, group: Group)
	local count, kind = group.count, group.kind
	local x, y
	if count > 0 then
		x, y = group.x / count, group.y / count
	else
		x, y = group.xs[1], group.ys[1]
	end
	local dx, dy = x - self.x, y - self.y
	local far = dx * dx + dy * dy
	-- Of a sound that can't be heard only those that are gone are looked for.
	local turn = if not kind.plays then 3 elseif far <= kind.near then 1 elseif far <= kind.middle then 2 else 3
	group.far = far
	if turn ~= group.turn then
		group.turn = turn
		group.due = group.asked + self.turns[turn]
	end
end

-- Into the group of where it is. That is asked in this pass.
local function take(self: Hums, source: any, make: () -> any)
	local sound, x, y = source:getAmbientSound(), source:getX(), source:getY()
	local cell = self.cell
	local kind = self.kinds[sound]
	if kind == nil then
		local offset = sound.falloffOffset
		local data = make()
		data.sound = sound
		kind = {
			sound = sound,
			byKey = {},
			data = data,
			count = 0,
			stale = false,
			plays = false,
			near = (NEAR * cell + offset) ^ 2,
			middle = (MIDDLE * cell + offset) ^ 2,
			offset = offset * offset,
		}
		self.kinds[sound] = kind
	end
	local key = `{math.floor(x / cell)} {math.floor(y / cell)}`
	local group = kind.byKey[key]
	if group == nil then
		group = {
			kind = kind,
			key = key,
			sources = {},
			xs = {},
			ys = {},
			volumes = {},
			asked = 0,
			due = 0,
			turn = 0,
			far = 0,
			count = 0,
			volume = 0,
			x = 0,
			y = 0,
			fresh = true,
			heard = 0,
			loud = 0,
			sumX = 0,
			sumY = 0,
		}
		kind.byKey[key] = group
		table.insert(self.groups, group)
	end
	table.insert(group.sources, source)
	table.insert(group.xs, x)
	table.insert(group.ys, y)
	table.insert(group.volumes, 0)
	group.asked, group.due = -math.huge, -math.huge
end

-- Has each source of a group say what it does now, if its sound can be heard at all. Those that are gone are taken out, and one that was carried
-- elsewhere is new there.
local function ask(self: Hums, group: Group)
	local sources, xs, ys, volumes = group.sources, group.xs, group.ys, group.volumes
	local plays = group.kind.plays
	local count, all, sumX, sumY, changed = 0, 0, 0, 0, false
	for i = #sources, 1, -1 do
		local source = sources[i]
		local x, y = xs[i], ys[i]
		local stands = source:isValid()
		-- A building has its place in these fields, and to call for it takes as long as all the rest.
		if not stands or (source.x or source:getX()) ~= x or (source.y or source:getY()) ~= y then
			local last = #sources
			sources[i], xs[i], ys[i], volumes[i] = sources[last], xs[last], ys[last], volumes[last]
			sources[last], xs[last], ys[last], volumes[last] = nil, nil, nil, nil
			changed = true
			if stands then
				table.insert(self.new, source)
			end
			continue
		end
		local volume = if plays and source:shouldAmbientSound() then source:getAmbientVolume() else 0
		if volume > LEAST then
			count += 1
			all += volume
			sumX += x
			sumY += y
		else
			volume = 0
		end
		if volume ~= volumes[i] then
			volumes[i] = volume
			changed = true
		end
	end
	if changed then
		group.kind.count += count - group.count
		group.count, group.volume, group.x, group.y, group.fresh = count, all, sumX, sumY, false
	end
end

-- What a group comes to at the listener's place, by Sound.calcFalloff and SoundControl.loopData. What it came to before is taken out of the sum.
local function listen(group: Group, x: number, y: number, falloff: number)
	local kind = group.kind
	local offset = kind.offset
	local heard, loud, sumX, sumY = 0, 0, 0, 0
	if group.turn > 1 then
		local base = math.min(falloff / math.max(group.far - offset, 1e-6), 1)
		heard, loud, sumX, sumY = group.count * base, group.volume * base, group.x * base, group.y * base
	else
		local xs, ys = group.xs, group.ys
		for i, volume in group.volumes do
			if volume > 0 then
				local atX, atY = xs[i], ys[i]
				local dx, dy = atX - x, atY - y
				local dst2 = dx * dx + dy * dy - offset
				local base = if dst2 > falloff then falloff / dst2 else 1
				heard += base
				loud += base * volume
				sumX += atX * base
				sumY += atY * base
			end
		end
	end
	if not kind.stale then
		local data = kind.data
		data.total += heard - group.heard
		data.totalVolume += loud - group.loud
		data.sumX += sumX - group.sumX
		data.sumY += sumY - group.sumY
	end
	group.fresh, group.heard, group.loud, group.sumX, group.sumY = true, heard, loud, sumX, sumY
end

-- plays says whether a sound can be heard at all, and make makes a SoundData. What it returns is the caller's until the next pass.
function Hums.pass(self: Hums, plays: (sound: any) -> boolean, make: () -> any): { any }
	local new = self.new
	for _ = 1, math.min(#new, Hums.TAKES) do
		take(self, table.remove(new) :: any, make)
	end

	self.passes += 1
	local passes, groups = self.passes, self.groups
	local position, falloff = Core.camera.position, Core.audio.falloff
	local moved = math.abs(position.x - self.x) > STEP or math.abs(position.y - self.y) > STEP
	if moved then
		self.x, self.y = position.x, position.y
	end
	-- What is new is heard from where the others were.
	local x, y = self.x, self.y
	for sound, kind in self.kinds do
		local now = plays(sound)
		if now ~= kind.plays then
			-- It has a file now, or lost it: all of its groups are to be asked.
			kind.plays = now
			for _, group in kind.byKey do
				group.turn, group.asked = 0, -math.huge
			end
			moved = true
		end
	end

	local whole = moved or passes % WHOLE == 0
	if whole then
		for _, kind in self.kinds do
			kind.stale = true
		end
	end

	local asks, size, left = 0, #groups, 0
	local empty, turns, counts = false, self.turns, self.counts
	-- A little more than what is due in each pass, so that those that began together don't all have their turn in one.
	local most = 0
	for turn, count in counts do
		local every = math.clamp(math.ceil(count / SHARES[turn]), 1, TURNS[turn])
		most += count / every
		turns[turn], counts[turn] = every, 0
	end
	most = if most > 0 then math.min(most * 1.25, Hums.MOST) else Hums.MOST
	local at = if self.from <= size then self.from else 1
	for _ = 1, size do
		local group = groups[at]
		if moved or group.turn == 0 then
			locate(self, group)
			group.fresh = false
		end
		local turn = group.turn
		counts[turn] += #group.sources
		if passes >= group.due then
			if asks >= most then
				left = if left == 0 then at else left
			else
				local every = turns[turn]
				asks += #group.sources
				-- New ones aren't all asked again in one pass.
				group.asked = if group.asked < 0 and turn > 1 then passes - at % every else passes
				group.due = group.asked + every
				ask(self, group)
				if #group.sources == 0 then
					empty = true
				elseif not group.fresh then
					locate(self, group)
				end
			end
		end
		if not group.fresh then
			listen(group, x, y, falloff)
		end
		at = if at == size then 1 else at + 1
	end
	self.from = if left == 0 then 1 else left

	if empty then
		for i = size, 1, -1 do
			local group = groups[i]
			if #group.sources == 0 then
				group.kind.byKey[group.key] = nil
				groups[i] = groups[#groups]
				groups[#groups] = nil
			end
		end
	end

	if whole then
		for _, kind in self.kinds do
			local data = kind.data
			data.total, data.totalVolume, data.sumX, data.sumY = 0, 0, 0, 0
			kind.stale = false
		end
		for _, group in groups do
			if group.count > 0 then
				local data = group.kind.data
				data.total += group.heard
				data.totalVolume += group.loud
				data.sumX += group.sumX
				data.sumY += group.sumY
			end
		end
	end
	local out = self.out
	table.clear(out)
	for _, kind in self.kinds do
		if kind.count > 0 and kind.plays then
			local data = kind.data
			-- Each has the pitch 1.
			data.volume, data.pitch = math.min(data.totalVolume, 1), data.totalVolume
			table.insert(out, data)
		end
	end
	return out
end

return Hums
