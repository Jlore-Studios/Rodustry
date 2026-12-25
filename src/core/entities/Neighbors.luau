--!strict
-- Rodustry: original file (GPL-3.0).
-- What a building needn't be told of its neighbors twice while a world is loaded (World.endMapLoad). Upstream has a building look for
-- its neighbors at each of its tiles, and each time it and all of them hear of it: onProximityAdded and onProximityUpdate. In the largest sector
-- that is 45,000 buildings that hear 800,000 times. Nearly all of those give what the one before gave, since nothing that they read has changed:
-- neighbors, floors, rotations and teams stay as they are during the load. So a class says that of its method, once, and then each building has it
-- once. Whatever says nothing is called as often as upstream does, and in the same order, a content pack's own blocks too.
--
-- What a method may read to be `own`: the tiles, and what blocks stand there, turned how, of which team; the building's list of neighbors and
-- its links; and what follows from its own block. It may write to the building, but nothing that another's reads during the load. It may not
-- read what a neighbor's method writes, as whether a container belongs to a core: a stack conveyor, a core and a payload conveyor do.
--
-- The methods are known by themselves, so a class that has its own in place of its parent's has said nothing.
local Neighbors = {}

type Method = (build: any, ...any) -> ()
type Holds = (build: any) -> boolean

-- By the method.
local own: { [Method]: boolean } = {}
local again: { [Method]: Holds | boolean } = {}
Neighbors.owned, Neighbors.settled = own, again

-- onProximityUpdate once, when the building has all of its neighbors, is all there is to it.
function Neighbors.own(update: Method)
	own[update] = true
	again[update] = true
end

-- onProximityUpdate or onProximityAdded once more, where nobody came or left, leaves everything as it is. But it counts how early the first one
-- comes, as it does for power graphs, whose buildings are in the order they came to it. With `holds`, that is so if it returns true.
function Neighbors.again(method: Method, holds: Holds?)
	again[method] = holds or true
end

function Neighbors.isOwn(update: Method): boolean
	return own[update] == true
end

-- Whether another call of the method, which the building had, changes nothing.
function Neighbors.isSettled(method: Method, build: any): boolean
	local holds = again[method]
	if type(holds) == "function" then
		return holds(build)
	end
	return holds == true
end

-- Which buildings have to hear of this one again at each of its further tiles, itself first, or nil if none has. Those that depend on more than
-- their method (`holds`) are among them, and are asked then.
function Neighbors.rest(build: any): { any }?
	local rest: { any }? = nil
	if again[build.onProximityUpdate] ~= true then
		rest = { build }
	end
	for _, other in build.proximity.items do
		if again[other.onProximityUpdate] ~= true then
			rest = rest or {}
			table.insert(rest :: { any }, other)
		end
	end
	if rest == nil and not Neighbors.isSettled(build.onProximityAdded, build) then
		rest = {}
	end
	return rest
end

return Neighbors
