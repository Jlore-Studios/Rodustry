--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/FogControl.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: what Java's threads do is run(), once an update; the circles of a turn are put together before any bit is set.

-- What each team sees through the fog of war: the tiles it has discovered (static fog) and those in its sight now
-- (dynamic fog).
--
-- The translation:
--   - Java draws the circles in two threads, which update() wakes. The port has one thread: run() is a turn of each,
--     and it comes at the end of each game update, as the pathfinders' does (core/ai/PathClock), where Java's come
--     whenever they get to it. An error in it reaches the caller, where Java's threads drop it.
--   - A FogEvent (upstream's @Struct FogEventStruct) is a long, two halves hi, lo, laid out as Java's: x and y in lo,
--     the radius and the team in hi. FogControl.FogEvent packs and reads it.
--   - fog is an array by team id + 1, with nil for a team that has none. It is fogField, and nil until it's needed.
--   - A team's first dynamic update is always due. Java has that from a clock that counts from 1970; here
--     lastDynamicMs starts at minus infinity, since the simulation's clock may start at 0.
local Bits = require("../arc/struct/Bits")
local BlockFlag = require("../world/meta/BlockFlag")
local Events = require("../arc/Events")
local EventType = require("./EventType")
local Groups = require("../gen/Groups")
local LongSeq = require("../arc/struct/LongSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")
local World = require("../core/World")

local FogControl = {}
FogControl.__index = FogControl

export type FogControl = any

local band, bor, lshift, rshift = bit32.band, bit32.bor, bit32.lshift, bit32.rshift

-- 25 FPS
local dynamicUpdateInterval = 1000 // 25

-- Static in Java too: the size of the world the fog is of.
local ww, wh = 0, 0

local FogEvent = {}
FogControl.FogEvent = FogEvent

function FogEvent.get(x: number, y: number, radius: number, team: number): (number, number)
	return bor(band(radius, 0xffff), lshift(band(team, 0xff), 16)), bor(band(x, 0xffff), lshift(band(y, 0xffff), 16))
end

function FogEvent.x(_hi: number, lo: number): number
	return band(lo, 0xffff)
end

function FogEvent.y(_hi: number, lo: number): number
	return rshift(lo, 16)
end

function FogEvent.radius(hi: number, _lo: number): number
	return band(hi, 0xffff)
end

function FogEvent.team(hi: number, _lo: number): number
	return band(rshift(hi, 16), 0xff)
end

local FogData = {}
FogData.__index = FogData
FogControl.FogData = FogData

function FogData.new(): any
	local len = ww * wh
	return setmetatable({
		-- dynamic double-buffered data for dynamic (live) coverage
		read = Bits.new(len),
		write = Bits.new(len),
		-- static map exploration fog
		staticData = Bits.new(len),
		-- last dynamic update timestamp.
		lastDynamicMs = -math.huge,
		-- if true, a dynamic fog update must be scheduled.
		dynamicUpdated = true,
	}, FogData)
end

local function hline(arr: Bits.Bits, x1: number, x2: number, y: number)
	if y < 0 or y >= wh then
		return
	end

	if x1 > x2 then
		x1, x2 = x2, x1
	end

	if x1 >= ww then
		return
	end
	if x2 < 0 then
		return
	end

	if x1 < 0 then
		x1 = 0
	end
	if x2 >= ww then
		x2 = ww - 1
	end
	x2 += 1
	local off = y * ww

	arr:set(off + x1, off + x2)
end

function FogControl.circle(arr: Bits.Bits, x: number, y: number, radius: number)
	local f = 1 - radius
	local ddFx, ddFy = 1, -2 * radius
	local px, py = 0, radius

	hline(arr, x, x, y + radius)
	hline(arr, x, x, y - radius)
	hline(arr, x - radius, x + radius, y)

	while px < py do
		if f >= 0 then
			py -= 1
			ddFy += 2
			f += ddFy
		end
		px += 1
		ddFx += 2
		f += ddFx
		hline(arr, x - px, x + px, y + py)
		hline(arr, x - px, x + px, y - py)
		hline(arr, x - py, x + py, y + px)
		hline(arr, x - py, x + py, y - px)
	end
end

local circle = FogControl.circle

-- By radius: how far circle goes to either side of its middle, in the row that is so many off it, from 1 for its own.
local reaches: { [number]: { number } } = {}

local function reachOf(radius: number): { number }
	local reach = reaches[radius]
	if reach == nil then
		reach = table.create(radius + 1, 0)
		reach[1] = radius
		local f = 1 - radius
		local ddFx, ddFy = 1, -2 * radius
		local px, py = 0, radius
		while px < py do
			if f >= 0 then
				py -= 1
				ddFy += 2
				f += ddFy
			end
			px += 1
			ddFx += 2
			f += ddFx
			reach[py + 1] = math.max(reach[py + 1], px)
			reach[px + 1] = math.max(reach[px + 1], py)
		end
		reaches[radius] = reach
	end
	return reach
end

-- What cover has of each row and hasn't set yet: from one x to another, or none (-1).
local lows: { number }, highs: { number } = {}, {}

-- The same bits as circle for each of some events, up to one of another team. In a crowd most circles lie in what the others have, so each row keeps
-- what hangs together, and only that is set. Returns the first event that isn't one of these.
local function cover(arr: Bits.Bits, events: any, first: number, team: number): number
	for y = #lows + 1, wh do
		lows[y], highs[y] = -1, -1
	end
	local at, bottom, top = first, wh, -1
	while at < events.size do
		local hi, lo = events:get(at)
		if FogEvent.team(hi, lo) ~= team then
			break
		end
		at += 1
		local radius = FogEvent.radius(hi, lo)
		if radius <= 0 then
			continue
		end
		-- radius is always +1 to keep up with visuals
		radius += 1
		local x, y, reach = FogEvent.x(hi, lo), FogEvent.y(hi, lo), reachOf(radius)
		local from, to = math.max(y - radius, 0), math.min(y + radius, wh - 1)
		bottom, top = math.min(bottom, from), math.max(top, to)
		for row = from, to do
			local half = reach[(if row < y then y - row else row - y) + 1]
			local x1, x2 = x - half, x + half
			if x1 >= ww or x2 < 0 then
				continue
			end
			if x1 < 0 then
				x1 = 0
			end
			if x2 >= ww then
				x2 = ww - 1
			end
			local low, high = lows[row + 1], highs[row + 1]
			if low < 0 then
				lows[row + 1], highs[row + 1] = x1, x2
			elseif x1 > high + 1 or x2 < low - 1 then
				arr:set(row * ww + low, row * ww + high + 1)
				lows[row + 1], highs[row + 1] = x1, x2
			else
				if x1 < low then
					lows[row + 1] = x1
				end
				if x2 > high then
					highs[row + 1] = x2
				end
			end
		end
	end
	for row = bottom, top do
		local low = lows[row + 1]
		if low >= 0 then
			arr:set(row * ww + low, row * ww + highs[row + 1] + 1)
			lows[row + 1] = -1
		end
	end
	return at
end

local function hasFogRadius(tile: any): boolean
	return tile.build ~= nil and not tile.build.team:isOnlyAI() and tile:block().flags:contains(BlockFlag.hasFogRadius)
end

local function buildEvent(build: any): (number, number)
	return FogEvent.get(build.tile.x, build.tile.y, Mathf.round(build:fogRadius()), build.team.id)
end

function FogControl.new(): FogControl
	local self: any = setmetatable({
		-- indexed by team
		fogField = nil,

		staticEvents = LongSeq.new(),
		dynamicEventQueue = LongSeq.new(),
		unitEventQueue = LongSeq.new(),
		dynamicEvents = LongSeq.new(100),

		justLoaded = false,
		loadedStatic = false,
		lastEntityUpdateIndex = 0,
	}, FogControl)

	Events.on(EventType.ResetEvent, function()
		self:stop()
	end)

	Events.on(EventType.WorldLoadEvent, function()
		self:stop()

		self.loadedStatic = false
		self.justLoaded = true
		ww = Vars.world:width()
		wh = Vars.world:height()

		-- all old buildings have static light scheduled around them
		if Vars.state.rules.fog and Vars.state.rules.staticFog then
			self:pushStaticBlocks(true)
			-- force draw all static stuff immediately
			self:updateStatic()

			self.loadedStatic = true
		end
	end)

	Events.run(EventType.Trigger.afterGameUpdate, function()
		self:run()
	end)

	Events.on(EventType.TileChangeEvent, function(event: any)
		local tile = event.tile
		if Vars.state.rules.fog and tile.build ~= nil and tile:isCenter() and hasFogRadius(tile) then
			local data = self:data(tile:team())
			if data ~= nil then
				data.dynamicUpdated = true
			end

			if Vars.state.rules.staticFog then
				-- TODO event per team?
				local hi, lo = FogEvent.get(tile.x, tile.y, Mathf.round(tile.build:fogRadius()), tile.build.team.id)
				self:pushEvent(hi, lo, false)
			end
		end
	end)

	-- on tile removed, dynamic fog goes away
	Events.on(EventType.TilePreChangeEvent, function(e: any)
		if Vars.state.rules.fog and hasFogRadius(e.tile) then
			local data = self:data(e.tile:team())
			if data ~= nil then
				data.dynamicUpdated = true
			end
		end
	end)

	-- unit dead -> fog updates
	Events.on(EventType.UnitDestroyEvent, function(e: any)
		if Vars.state.rules.fog and self.fogField[e.unit.team.id + 1] ~= nil then
			self.fogField[e.unit.team.id + 1].dynamicUpdated = true
		end
	end)

	-- SaveVersion requires what needs Vars whole.
	local SaveVersion = (require :: any)("../io/SaveVersion")
	SaveVersion.addCustomChunk("static-fog-data", self)

	return self
end

function FogControl.getDiscovered(self: FogControl, team: any): Bits.Bits?
	local data = self:data(team)
	return if data == nil then nil else data.staticData
end

function FogControl.isDiscovered(self: FogControl, team: any, x: number, y: number): boolean
	if not Vars.state.rules.staticFog or not Vars.state.rules.fog or team == nil or team:isAI() then
		return true
	end

	local data = self:getDiscovered(team)
	if data == nil then
		return false
	end
	if x < 0 or y < 0 or x >= ww or y >= wh then
		return false
	end
	return data:get(x + y * ww)
end

function FogControl.isVisible(self: FogControl, team: any, x: number, y: number): boolean
	return self:isVisibleTile(team, World.toTile(x), World.toTile(y))
end

function FogControl.isVisibleTile(self: FogControl, team: any, x: number, y: number): boolean
	if not Vars.state.rules.fog or team == nil or team:isAI() then
		return true
	end

	local data = self:data(team)
	if data == nil then
		return false
	end
	return data.read:get(Mathf.clamp(x, 0, ww - 1) + Mathf.clamp(y, 0, wh - 1) * ww)
end

function FogControl.resetFog(self: FogControl)
	self.fogField = nil
end

function FogControl.data(self: FogControl, team: any): any?
	return if self.fogField == nil then nil else self.fogField[team.id + 1]
end

function FogControl.stop(self: FogControl)
	self.lastEntityUpdateIndex = 0
	self.fogField = nil
	self.staticEvents:clear()
	self.dynamicEvents:clear()
end

-- initial: whether this is the initial update; if true, does not update renderer
function FogControl.pushStaticBlocks(self: FogControl, initial: boolean)
	if self.fogField == nil then
		self.fogField = {}
	end

	for _, build in Groups.build do
		if build.block.flags:contains(BlockFlag.hasFogRadius) then
			if self.fogField[build.team.id + 1] == nil then
				self.fogField[build.team.id + 1] = FogData.new()
			end

			local hi, lo = buildEvent(build)
			self:pushEvent(hi, lo, initial)
		end
	end
end

-- skipRender: whether the event is passed to the fog renderer
function FogControl.pushEvent(self: FogControl, hi: number, lo: number, skipRender: boolean)
	if not Vars.state.rules.staticFog then
		return
	end

	self.staticEvents:add(hi, lo)
	-- A headless game has no player or renderer; nor has the port's, until a view gives it both.
	if
		not skipRender
		and not Vars.headless
		and Vars.player ~= nil
		and Vars.renderer ~= nil
		and FogEvent.team(hi, lo) == Vars.player.team.id
	then
		Vars.renderer.fog:handleEvent(hi, lo)
	end
end

function FogControl.forceUpdate(self: FogControl, team: any, build: any)
	if Vars.state.rules.fog and self.fogField[team.id + 1] ~= nil then
		self.fogField[team.id + 1].dynamicUpdated = true

		if Vars.state.rules.staticFog then
			local hi, lo = buildEvent(build)
			self:pushEvent(hi, lo, false)
		end
	end
end

function FogControl.update(self: FogControl)
	if self.fogField == nil then
		self.fogField = {}
	end

	-- force update static
	if Vars.state.rules.staticFog and not self.loadedStatic then
		self:pushStaticBlocks(false)
		self:updateStatic()
		self.loadedStatic = true
	end

	-- clear to prepare for queuing fog radius from units and buildings
	self.dynamicEventQueue:clear()

	-- update fog visibility manually
	if Vars.state.rules.fog and not Vars.headless and Groups.build:size() > 0 then
		local size = Groups.build:size()
		local chunkSize = 5 -- fraction of entity list to iterate each frame
		local chunks = math.min(chunkSize, size)

		local iterated = math.max(1, size // chunks)
		local steps = 0
		local i = self.lastEntityUpdateIndex % size

		while steps < iterated do
			Groups.build:index(i):updateFogVisibility()

			steps += 1
			i += 1

			if i >= size then
				i = 0
			end
		end

		self.lastEntityUpdateIndex = i
	end

	for _, team in Vars.state.teams.present do
		-- AI teams do not have fog
		if not team.team:isOnlyAI() then
			-- separate for each team
			self.unitEventQueue:clear()

			local data = self.fogField[team.team.id + 1]

			if data == nil then
				data = FogData.new()
				self.fogField[team.team.id + 1] = data
			end

			-- TODO slow?
			for _, unit in team.units do
				local tx, ty = unit:tileX(), unit:tileY()
				local pos = tx + ty * ww
				if unit.type.fogRadius <= 0 then
					continue
				end
				local hi, lo = FogEvent.get(tx, ty, Num.toInt(unit.type.fogRadius), team.team.id)

				-- always update the dynamic events, but only *flush* the results when necessary?
				self.unitEventQueue:add(hi, lo)

				if unit.lastFogPos ~= pos then
					self:pushEvent(hi, lo, false)
					unit.lastFogPos = pos
					data.dynamicUpdated = true
				end
			end

			-- if it's time for an update, flush *everything* onto the update queue
			if data.dynamicUpdated and Time.timeSinceMillis(data.lastDynamicMs) > dynamicUpdateInterval then
				data.dynamicUpdated = false
				data.lastDynamicMs = Time.millis()

				-- add building updates
				for _, build in Vars.indexer:getFlagged(team.team, BlockFlag.hasFogRadius) do
					self.dynamicEventQueue:add(buildEvent(build))
				end

				-- add unit updates
				self.dynamicEventQueue:addAll(self.unitEventQueue)
			end
		end
	end

	if self.dynamicEventQueue.size > 0 then
		-- flush unit events over when something happens
		self.dynamicEvents:clear()
		self.dynamicEvents:addAll(self.dynamicEventQueue)
		self.dynamicEventQueue:clear()

		-- force update so visibility doesn't have a pop-in
		if self.justLoaded then
			self:updateDynamic(Bits.new(256))
			self.justLoaded = false
		end
	end
end

-- A turn of each of Java's threads, if update() has events for it. Not upstream's.
function FogControl.run(self: FogControl)
	if self.fogField == nil then
		return
	end
	if Vars.state.rules.staticFog and self.staticEvents.size > 0 then
		self:updateStatic()
	end
	if self.dynamicEvents.size > 0 then
		self:updateDynamic(Bits.new(256))
	end
end

function FogControl.updateStatic(self: FogControl)
	for i = 0, self.staticEvents.size - 1 do
		local hi, lo = self.staticEvents:get(i)
		local data = self.fogField[FogEvent.team(hi, lo) + 1]
		if data ~= nil then
			circle(data.staticData, FogEvent.x(hi, lo), FogEvent.y(hi, lo), FogEvent.radius(hi, lo))
		end
	end
	self.staticEvents:clear()
end

function FogControl.updateDynamic(self: FogControl, cleared: Bits.Bits)
	cleared:clear()

	-- draw step
	local events, at = self.dynamicEvents, 0
	while at < events.size do
		local hi, lo = events:get(at)
		local rad, team = FogEvent.radius(hi, lo), FogEvent.team(hi, lo)
		local data = self.fogField[team + 1]
		if rad <= 0 or data == nil then
			at += 1
			continue
		end

		-- clear the buffer, since it is being re-drawn
		if not cleared:get(team) then
			cleared:set(team)

			data.write:clear()
		end

		at = cover(data.write, events, at, team)
	end
	self.dynamicEvents:clear()

	-- swap step
	for i = 0, 255 do
		if cleared:get(i) then
			local data = self.fogField[i + 1]

			-- swap buffers, flushing the data that was just drawn
			data.read, data.write = data.write, data.read
		end
	end
end

function FogControl.write(self: FogControl, stream: any)
	local used = 0
	for i = 0, 255 do
		if self.fogField[i + 1] ~= nil then
			used += 1
		end
	end

	stream:writeByte(used)
	stream:writeShort(Vars.world:width())
	stream:writeShort(Vars.world:height())

	for i = 0, 255 do
		if self.fogField[i + 1] ~= nil then
			stream:writeByte(i)
			local data = self.fogField[i + 1].staticData
			local size = ww * wh

			local pos = 0
			while pos < size do
				local consecutives = 0
				local cur = data:get(pos)
				while consecutives < 127 and pos < size do
					if cur ~= data:get(pos) then
						break
					end

					consecutives += 1
					pos += 1
				end
				local mask = if cur then 0b1000_0000 else 0
				stream:write(bor(mask, consecutives))
			end
		end
	end
end

function FogControl.read(self: FogControl, stream: any, _length: number?)
	if self.fogField == nil then
		self.fogField = {}
	end

	local teams = stream:readUnsignedByte()
	local w, h = stream:readShort(), stream:readShort()
	local len = w * h

	ww = w
	wh = h

	for _ = 1, teams do
		local team = stream:readUnsignedByte()
		self.fogField[team + 1] = FogData.new()

		local pos = 0
		local bools = self.fogField[team + 1].staticData

		while pos < len do
			local data = band(stream:readByte(), 0xff)
			local sign = band(data, 0b1000_0000) ~= 0
			local consec = band(data, 0b0111_1111)

			if sign then
				bools:set(pos, pos + consec)
				pos += consec
			else
				pos += consec
			end
		end
	end
end

function FogControl.shouldWrite(self: FogControl): boolean
	return Vars.state.rules.fog and Vars.state.rules.staticFog and self.fogField ~= nil
end

return FogControl
