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
--   - Each group is asked every few passes, those that are near more often (TURNS). No pass asks more than MOST: what is left over is first in the next.
--   - Those of a near group are each heard from where they are. A group farther off is heard from the middle of those that hum: by 1/d^2 that is
--     within some 3 percent, a quarter of a decibel.
--   - While nobody has moved and a group has said nothing new, it comes to what it came to before.
-- SoundControl's glide of a tenth of a second and more goes over all of it, as before.
local Core = require("../arc/Core")

local Hums = {}
Hums.__index = Hums

-- Up to how many cells from the listener a group is near, and not far off, and every how many passes one that is near, not far off and far off is asked.
local NEAR, MIDDLE = 2.5, 8
local TURNS = table.freeze({ 5, 20, 60 })
Hums.TURNS = TURNS
-- How many sources a pass asks at most, but for the rest of a group, and how many new ones it takes in.
Hums.MOST, Hums.TAKES = 250, 500
-- For how many units of the listener's way what was found holds.
local STEP = 1
-- What is quieter hums for nobody: upstream's.
local LEAST = 0.00001

type Group = {
	sound: any,
	key: string,
	sources: { any },
	xs: { number },
	ys: { number },
	volumes: { number },
	-- In which pass it was last asked.
	asked: number,
	-- How many hum, all their volumes, and all their places.
	count: number,
	volume: number,
	x: number,
	y: number,
	-- What it comes to for the listener: upstream's total, totalVolume, sumX and sumY. Not known while fresh is false.
	fresh: boolean,
	heard: number,
	loud: number,
	sumX: number,
	sumY: number,
}

export type Hums = typeof(setmetatable(
	{} :: {
		cell: number,
		groups: { Group },
		byKey: { [any]: { [string]: Group } },
		new: { any },
		passes: number,
		-- The group that the next pass begins with, and where the listener was.
		from: number,
		x: number,
		y: number,
		out: { any },
		-- What each sound comes to in this pass.
		sums: { [any]: any },
	},
	Hums
))

function Hums.new(cell: number): Hums
	return setmetatable({
		cell = cell,
		groups = {} :: { Group },
		byKey = {} :: { [any]: { [string]: Group } },
		new = {} :: { any },
		passes = 0,
		from = 1,
		x = math.huge,
		y = math.huge,
		out = {} :: { any },
		sums = {} :: { [any]: any },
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

-- Into the group of where it is. That is asked in this pass.
local function take(self: Hums, source: any)
	local sound, x, y = source:getAmbientSound(), source:getX(), source:getY()
	local key = `{math.floor(x / self.cell)} {math.floor(y / self.cell)}`
	local ofSound = self.byKey[sound]
	if ofSound == nil then
		ofSound = {}
		self.byKey[sound] = ofSound
	end
	local group = ofSound[key]
	if group == nil then
		group = {
			sound = sound,
			key = key,
			sources = {},
			xs = {},
			ys = {},
			volumes = {},
			asked = 0,
			count = 0,
			volume = 0,
			x = 0,
			y = 0,
			fresh = false,
			heard = 0,
			loud = 0,
			sumX = 0,
			sumY = 0,
		}
		ofSound[key] = group
		table.insert(self.groups, group)
	end
	table.insert(group.sources, source)
	table.insert(group.xs, x)
	table.insert(group.ys, y)
	table.insert(group.volumes, 0)
	group.asked = -math.huge
end

-- Has each source of a group say what it does now, if its sound can be heard at all (plays). Those that are gone are taken out, and one that was carried elsewhere is new there.
local function ask(self: Hums, group: Group, plays: boolean)
	local sources, xs, ys, volumes = group.sources, group.xs, group.ys, group.volumes
	local count, all, sumX, sumY, changed = 0, 0, 0, 0, false
	for i = #sources, 1, -1 do
		local source = sources[i]
		local x, y = xs[i], ys[i]
		local stands = source:isValid()
		if not stands or source:getX() ~= x or source:getY() ~= y then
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
		group.count, group.volume, group.x, group.y, group.fresh = count, all, sumX, sumY, false
	end
end

-- What a group comes to at the listener's place, by Sound.calcFalloff and SoundControl.loopData. far: how far off its middle is, squared.
local function listen(group: Group, x: number, y: number, far: number, near: number, falloff: number, offset: number)
	group.fresh = true
	if far > near then
		local base = math.min(falloff / math.max(far - offset, 1e-6), 1)
		group.heard, group.loud = group.count * base, group.volume * base
		group.sumX, group.sumY = group.x * base, group.y * base
		return
	end
	local heard, loud, sumX, sumY = 0, 0, 0, 0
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
	group.heard, group.loud, group.sumX, group.sumY = heard, loud, sumX, sumY
end

-- plays says whether a sound can be heard at all, and make makes a SoundData. What it returns is the caller's until the next pass.
function Hums.pass(self: Hums, plays: (sound: any) -> boolean, make: () -> any): { any }
	local new = self.new
	for _ = 1, math.min(#new, Hums.TAKES) do
		take(self, table.remove(new))
	end

	self.passes += 1
	local passes, groups, cell = self.passes, self.groups, self.cell
	local position, falloff = Core.camera.position, Core.audio.falloff
	local x, y = position.x, position.y
	local moved = math.abs(x - self.x) > STEP or math.abs(y - self.y) > STEP
	if moved then
		self.x, self.y = x, y
	else
		-- What isn't fresh is heard from where the others were.
		x, y = self.x, self.y
	end

	local sums = self.sums
	for _, sum in sums do
		sum.total, sum.totalVolume, sum.sumX, sum.sumY = 0, 0, 0, 0
	end
	local asks, size, left = 0, #groups, 0
	local from = if self.from <= size then self.from else 1
	for i = 0, size - 1 do
		local at = (from + i - 1) % size + 1
		local group = groups[at]
		local sound = group.sound
		local isHeard = plays(sound)
		local count = group.count
		local reach = NEAR * cell + sound.falloffOffset
		local far, turn = 0, 1
		if count > 0 then
			local dx, dy = group.x / count - x, group.y / count - y
			far = dx * dx + dy * dy
			local middle = MIDDLE * cell + sound.falloffOffset
			turn = if far <= reach * reach then 1 elseif far <= middle * middle then 2 else 3
		else
			local dx, dy = group.xs[1] - x, group.ys[1] - y
			local dst2, middle = dx * dx + dy * dy, MIDDLE * cell
			turn = if dst2 <= reach * reach then 1 elseif dst2 <= middle * middle then 2 else 3
		end
		if not isHeard then
			-- Only whether they still stand.
			turn = 3
		end
		if passes - group.asked >= TURNS[turn] then
			if asks >= Hums.MOST then
				left = if left == 0 then at else left
			else
				asks += #group.sources
				-- New ones aren't all asked again in one pass.
				group.asked = if group.asked < 0 and turn > 1 then passes - at % TURNS[turn] else passes
				ask(self, group, isHeard)
				count = group.count
				if count > 0 then
					local dx, dy = group.x / count - x, group.y / count - y
					far = dx * dx + dy * dy
				end
			end
		end
		if count == 0 or not isHeard then
			continue
		end
		if moved or not group.fresh then
			listen(group, x, y, far, reach * reach, falloff, sound.falloffOffset * sound.falloffOffset)
		end
		local sum = sums[sound]
		if sum == nil then
			sum = make()
			sum.sound, sum.total, sum.totalVolume, sum.sumX, sum.sumY = sound, 0, 0, 0, 0
			sums[sound] = sum
		end
		sum.total += group.heard
		sum.totalVolume += group.loud
		sum.sumX += group.sumX
		sum.sumY += group.sumY
	end
	self.from = if left == 0 then 1 else left

	-- Those that nobody is in any more.
	for i = size, 1, -1 do
		local group = groups[i]
		if #group.sources == 0 then
			self.byKey[group.sound][group.key] = nil
			groups[i] = groups[#groups]
			groups[#groups] = nil
		end
	end

	local out = self.out
	table.clear(out)
	for _, sum in sums do
		if sum.totalVolume > 0 then
			-- Each has the pitch 1.
			sum.volume, sum.pitch = math.min(sum.totalVolume, 1), sum.totalVolume
			table.insert(out, sum)
		end
	end
	return out
end

return Hums
