--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A Tower Defense map's path: straight runs from corner to corner. How far along it a point is, what is at a distance
-- along it, and which tiles it covers. Distances are world units but where they say tiles.
local TowerPath = {}
TowerPath.__index = TowerPath

local tilesize = 8

export type TowerPath = typeof(setmetatable(
	{} :: {
		-- The corners, and how far along the path each is.
		xs: { number },
		ys: { number },
		at: { number },
		length: number,
	},
	TowerPath
))

function TowerPath.new(corners: { { number } }): TowerPath
	local xs, ys, at = {}, {}, {}
	local length = 0
	for i, corner in corners do
		xs[i], ys[i] = corner[1] * tilesize, corner[2] * tilesize
		if i > 1 then
			length += math.sqrt((xs[i] - xs[i - 1]) ^ 2 + (ys[i] - ys[i - 1]) ^ 2)
		end
		at[i] = length
	end
	return table.freeze(setmetatable({ xs = xs, ys = ys, at = at, length = length }, TowerPath))
end

-- The run that a distance along the path is on, or the one before if it is at a corner. `near` is one that it was on a while ago.
function TowerPath.run(self: TowerPath, along: number, near: number): number
	local at = self.at
	local run = if at[near] < along then near else 1
	while run < #at - 1 and at[run + 1] < along do
		run += 1
	end
	return run
end

-- The point a distance along the path. Before its start is the start, and past its end the end. `run` says that it is on that one or
-- a later one.
function TowerPath.point(self: TowerPath, along: number, run: number?): (number, number)
	local xs, ys, at = self.xs, self.ys, self.at
	for i = run or 1, #xs - 1 do
		if along < at[i + 1] then
			local t = math.max(along - at[i], 0) / (at[i + 1] - at[i])
			return xs[i] + (xs[i + 1] - xs[i]) * t, ys[i] + (ys[i + 1] - ys[i]) * t
		end
	end
	return xs[#xs], ys[#ys]
end

-- The nearest point of the path's part between two distances along it: how far along, and how far away. `run` is the run that `from` is on.
function TowerPath.nearest(
	self: TowerPath,
	x: number,
	y: number,
	from: number,
	to: number,
	run: number?
): (number, number)
	local xs, ys, at = self.xs, self.ys, self.at
	local best, bestDst = from, math.huge
	for i = run or 1, #xs - 1 do
		if at[i] > to then
			break
		elseif at[i + 1] >= from then
			local dx, dy, length = xs[i + 1] - xs[i], ys[i + 1] - ys[i], at[i + 1] - at[i]
			local t = ((x - xs[i]) * dx + (y - ys[i]) * dy) / length
			t = math.clamp(t, math.max(from - at[i], 0), math.min(to - at[i], length))
			local px, py = xs[i] + dx * t / length, ys[i] + dy * t / length
			local dst = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
			if dst < bestDst then
				best, bestDst = at[i] + t, dst
			end
		end
	end
	return best, bestDst
end

-- Whether a tile is on the path, which reaches this many tiles to each side of its middle line, and as many past each corner and both
-- ends: they are square. Every run goes along the tiles' rows or their columns.
function TowerPath.covers(self: TowerPath, x: number, y: number, reach: number): boolean
	local xs, ys = self.xs, self.ys
	local left, right = (x - reach - 0.5) * tilesize, (x + reach + 0.5) * tilesize
	local bottom, top = (y - reach - 0.5) * tilesize, (y + reach + 0.5) * tilesize
	for i = 1, #xs - 1 do
		if
			math.max(xs[i], xs[i + 1]) >= left
			and math.min(xs[i], xs[i + 1]) <= right
			and math.max(ys[i], ys[i + 1]) >= bottom
			and math.min(ys[i], ys[i + 1]) <= top
		then
			return true
		end
	end
	return false
end

return TowerPath
