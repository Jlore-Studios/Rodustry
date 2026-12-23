--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/MapMarkers.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: JsonIO is required on first use.

-- The map's markers by id, and the lists of the ones shown in the world, on the minimap and as lights. A marker holds
-- its place in each list (world, minimap and light), or -1 when it isn't in it.
--
-- for _, marker in markers iterates worldMarkers, as Java's deprecated iterator does.
local Class = require("../java/Class")
local IntMap = require("../arc/struct/IntMap")
local Seq = require("../arc/struct/Seq")

local OBJECTIVE_MARKER = Class.forName("mindustry.game.MapObjectives$ObjectiveMarker")

-- On first use: it requires Vars, whose GameState holds a MapMarkers.
local function jsonIO(): any
	return (require :: any)("../io/JsonIO")
end

local MapMarkers = {}
MapMarkers.__index = MapMarkers

export type MapMarkers = typeof(setmetatable(
	{} :: {
		-- Maps marker unique ID to marker.
		map: IntMap.IntMap,
		worldMarkers: Seq.Seq,
		mapMarkers: Seq.Seq,
		lightMarkers: Seq.Seq,
	},
	MapMarkers
))
type Getter = (marker: any) -> number
type Setter = (marker: any, index: number) -> ()

local function getWorld(m: any): number
	return m.world
end
local function setWorld(m: any, i: number)
	m.world = i
end
local function getMinimap(m: any): number
	return m.minimap
end
local function setMinimap(m: any, i: number)
	m.minimap = i
end
local function getLight(m: any): number
	return m.light
end
local function setLight(m: any, i: number)
	m.light = i
end

function MapMarkers.new(): MapMarkers
	return setmetatable({
		map = IntMap.new(),
		worldMarkers = Seq.new(false),
		mapMarkers = Seq.new(false),
		lightMarkers = Seq.new(false),
	}, MapMarkers)
end

local function setMarker(markers: Seq.Seq, curr: any, prev: any, getter: Getter, setter: Setter)
	local currIndex = getter(curr)

	if prev ~= nil and getter(prev) ~= -1 then
		local prevIndex = getter(prev)
		if currIndex ~= -1 then
			-- both markers visible, replace previous with current
			setter(curr, prevIndex)
			markers:set(prevIndex, curr)
		else
			-- previous marker visible but not current
			setter(markers:peek(), prevIndex)
			markers:removeInt(prevIndex)
		end
	else
		if currIndex ~= -1 then
			setter(curr, markers.size)
			markers:add(curr)
		end
	end
end

local function removeMarker(markers: Seq.Seq, index: number, setter: Setter)
	if index ~= -1 then
		setter(markers:peek(), index)
		markers:removeInt(index)
	end
end

function MapMarkers.clear(self: MapMarkers)
	self.worldMarkers:clear()
	self.mapMarkers:clear()
	self.lightMarkers:clear()
	self.map:clear()
end

function MapMarkers.add(self: MapMarkers, id: number, marker: any?)
	if marker == nil then
		return
	end
	local prev = self.map:put(id, marker)
	setMarker(self.worldMarkers, marker, prev, getWorld, setWorld)
	setMarker(self.mapMarkers, marker, prev, getMinimap, setMinimap)
	setMarker(self.lightMarkers, marker, prev, getLight, setLight)
end

function MapMarkers.remove(self: MapMarkers, id: number)
	local prev = self.map:remove(id)

	if prev ~= nil then
		removeMarker(self.worldMarkers, prev.world, setWorld)
		removeMarker(self.mapMarkers, prev.minimap, setMinimap)
		removeMarker(self.lightMarkers, prev.light, setLight)
	end
end

function MapMarkers.get(self: MapMarkers, id: number): any?
	return self.map:get(id)
end

function MapMarkers.has(self: MapMarkers, id: number): boolean
	return self:get(id) ~= nil
end

function MapMarkers.size(self: MapMarkers): number
	return self.map.size
end

function MapMarkers.write(self: MapMarkers, stream: any)
	jsonIO().writeBytes(self.map, OBJECTIVE_MARKER, stream)
end

function MapMarkers.read(self: MapMarkers, stream: any)
	self.worldMarkers:clear()
	self.mapMarkers:clear()
	self.lightMarkers:clear()
	self.map = jsonIO().readBytes(IntMap, OBJECTIVE_MARKER, stream)

	for _, entry in self.map:entries() do
		local marker = entry.value

		if marker.world ~= -1 then
			marker.world = self.worldMarkers:add(marker).size - 1
		end
		if marker.minimap ~= -1 then
			marker.minimap = self.mapMarkers:add(marker).size - 1
		end
		if marker.light ~= -1 then
			marker.light = self.lightMarkers:add(marker).size - 1
		end
	end
end

function MapMarkers.updateMarker(
	_self: MapMarkers,
	markers: Seq.Seq,
	marker: any,
	visible: boolean,
	getter: Getter,
	setter: Setter
)
	if (getter(marker) ~= -1) == visible then
		return -- nothing to change
	end

	if not visible then
		setter(markers:peek(), getter(marker))
		markers:removeInt(getter(marker))
		setter(marker, -1)
	else
		setter(marker, markers.size)
		markers:add(marker)
	end
end

function MapMarkers.__iter(self: MapMarkers): any
	return (getmetatable(self.worldMarkers :: any) :: any).__iter(self.worldMarkers)
end

return MapMarkers
