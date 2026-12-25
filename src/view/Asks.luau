--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client asks its server about the buildings that come to its view. A belt or a pipe that stood still (src/view/Horizon) has
-- what it had when it was last live, and the server sends of them only what a player opens. So as they become live, the client
-- asks what they hold, those near the view first. The server answers with a block snapshot, which arrives, in order with whatever
-- else happens to them. One that stands still again before its turn isn't asked for.
--
-- Up to MOST go at once, since one that has yet to be told hands what it had to the next, which has been. After so many it is quiet for as
-- long as they take at STEP in every EVERY ticks.
--
-- The server tells nothing of what is in the fog of the player's team. So one of those waits until the fog is off it, and STEP of them are looked
-- at every EVERY ticks.
local Asks = {}

-- The intent (docs/API.md), and the most places that one has.
Asks.INTENT, Asks.MOST = "showBuildings", 256
Asks.STEP, Asks.EVERY = 64, 12
-- A place is y * ROW + x.
Asks.ROW = 32768

-- Those that wait, from `first` on. It belongs to a world: Horizon keeps it with all else that it knows of one.
type Line = { builds: { any }, first: number }
export type Asks = { near: Line, outer: Line, hidden: { any }, waits: { [any]: boolean }, from: number, look: number }

function Asks.new(): Asks
	return {
		near = { builds = {}, first = 1 },
		outer = { builds = {}, first = 1 },
		-- those in the fog
		hidden = {},
		waits = {},
		-- when it may ask again
		from = -math.huge,
		-- when it looks at the hidden ones again
		look = -math.huge,
	}
end

-- One became live, near the view or not.
function Asks.add(self: Asks, build: any, near: boolean)
	if not self.waits[build] then
		self.waits[build] = true
		table.insert(if near then self.near.builds else self.outer.builds, build)
	end
end

local function take(
	self: Asks,
	line: Line,
	lives: (build: any) -> boolean,
	hides: ((build: any) -> boolean)?,
	places: { number },
	looked: number
): number
	local builds = line.builds
	while line.first <= #builds and looked < Asks.MOST do
		looked += 1
		local build = builds[line.first]
		line.first += 1
		if build.tile.build ~= build or not lives(build) then
			self.waits[build] = nil
		elseif hides ~= nil and hides(build) then
			table.insert(self.hidden, build)
		else
			self.waits[build] = nil
			table.insert(places, build.tile.y * Asks.ROW + build.tile.x)
		end
	end
	if line.first > #builds then
		table.clear(builds)
		line.first = 1
	end
	return looked
end

-- Has the first of the hidden ones wait with the others, whether the fog is off them or not: those that are hidden still come last again.
local function look(self: Asks, clock: number)
	local hidden = self.hidden
	if #hidden == 0 or clock < self.look then
		return
	end
	self.look = clock + Asks.EVERY
	local size = math.min(#hidden, Asks.STEP)
	table.move(hidden, 1, size, #self.near.builds + 1, self.near.builds)
	table.move(hidden, size + 1, #hidden + size, 1)
end

-- The places to ask for now, by a clock in ticks, or nil. lives says whether one that waited is live still, and hides whether it is in the fog.
function Asks.next(
	self: Asks,
	clock: number,
	lives: (build: any) -> boolean,
	hides: ((build: any) -> boolean)?
): { number }?
	if clock < self.from or next(self.waits) == nil then
		return nil
	end
	look(self, clock)
	local places: { number } = {}
	take(self, self.outer, lives, hides, places, take(self, self.near, lives, hides, places, 0))
	if #places == 0 then
		return nil
	end
	self.from = clock + math.ceil(#places / Asks.STEP) * Asks.EVERY
	return places
end

return Asks
