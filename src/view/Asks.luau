--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client asks its server about the buildings that come to its view. A belt or a pipe that stood still (src/view/Horizon) has
-- what it had when it was last live, and the server sends of them only what a player opens. So as they become live, the client
-- asks what they hold, those near the view first. The server answers with a block snapshot, which arrives, in order with whatever
-- else happens to them. One that stands still again before its turn isn't asked for.
--
-- Up to MOST go at once, since one that has yet to be told hands what it had to the next, which has been. After so many it is quiet for as
-- long as they take at STEP in every EVERY ticks.
local Asks = {}

-- The intent (docs/API.md), and the most places that one has.
Asks.INTENT, Asks.MOST = "showBuildings", 256
Asks.STEP, Asks.EVERY = 64, 12
-- A place is y * ROW + x.
Asks.ROW = 32768

-- Those that wait, from `first` on. It belongs to a world: Horizon keeps it with all else that it knows of one.
type Line = { builds: { any }, first: number }
export type Asks = { near: Line, outer: Line, waits: { [any]: boolean }, from: number }

function Asks.new(): Asks
	return {
		near = { builds = {}, first = 1 },
		outer = { builds = {}, first = 1 },
		waits = {},
		-- when it may ask again
		from = -math.huge,
	}
end

-- One became live, near the view or not.
function Asks.add(self: Asks, build: any, near: boolean)
	if not self.waits[build] then
		self.waits[build] = true
		table.insert(if near then self.near.builds else self.outer.builds, build)
	end
end

local function take(self: Asks, line: Line, lives: (build: any) -> boolean, places: { number })
	local builds = line.builds
	while line.first <= #builds and #places < Asks.MOST do
		local build = builds[line.first]
		line.first += 1
		self.waits[build] = nil
		if build.tile.build == build and lives(build) then
			table.insert(places, build.tile.y * Asks.ROW + build.tile.x)
		end
	end
	if line.first > #builds then
		table.clear(builds)
		line.first = 1
	end
end

-- The places to ask for now, by a clock in ticks, or nil. lives says whether one that waited is live still.
function Asks.next(self: Asks, clock: number, lives: (build: any) -> boolean): { number }?
	if clock < self.from or next(self.waits) == nil then
		return nil
	end
	local places: { number } = {}
	take(self, self.near, lives, places)
	take(self, self.outer, lives, places)
	if #places == 0 then
		return nil
	end
	self.from = clock + math.ceil(#places / Asks.STEP) * Asks.EVERY
	return places
end

return Asks
