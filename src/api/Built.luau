--!strict
-- Rodustry: original file (GPL-3.0).
-- What the players of a world have built, as the events blocksBuilt and unitBuilt (docs/API.md, "A world"). A player finishes hundreds of
-- blocks in a minute with a schematic, so theirs are told together, once a second.
--
--   local built = Built.listen(now, push)      while the world's other listeners are collected
--   built:update()                             after each update of the world
--   built:flush()                              before a player is gone
--
-- It only reads the game.
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType") :: any

local Built = {}
Built.__index = Built

-- For how many ticks a player's blocks are counted before they are told.
Built.TICKS = 60

type Count = { player: string, team: string, blocks: { [string]: number } }

export type Built = typeof(setmetatable(
	{} :: {
		now: () -> number,
		push: (event: any) -> (),
		-- In the order in which the players began, and since when.
		counts: { Count },
		since: number,
		-- The core units that each player has had in this world, by their id.
		had: { [string]: { [string]: boolean } },
	},
	Built
))

-- The player at a unit's controls, if there is one. One without a connection is a client's own idea of a player, and none of
-- the world's.
local function playerOf(unit: any): any
	local player = if unit ~= nil and unit:isPlayer() then unit:getPlayer() else nil
	return if player ~= nil and player.con ~= nil then player else nil
end

-- Who built a block or set it last, if they still play in its team. Upstream keeps their name alone, and no two have the same.
local function accessed(build: any): any
	local name = build.lastAccessed
	if name ~= nil then
		for _, player in build.team:data().players:toArray() do
			if player.con ~= nil and player:coloredName() == name then
				return player
			end
		end
	end
	return nil
end

local function count(self: Built, e: any)
	local player = playerOf(e.unit)
	if e.breaking or player == nil then
		return
	end
	local id, team, block = player.con.uuid, e.team.name, e.tile:block().name
	if #self.counts == 0 then
		self.since = self.now()
	end
	for _, one in self.counts do
		if one.player == id and one.team == team then
			one.blocks[block] = (one.blocks[block] or 0) + 1
			return
		end
	end
	table.insert(self.counts, { player = id, team = team, blocks = { [block] = 1 } })
end

local function makes(block: any): boolean
	for _, name in { "UnitFactory", "Reconstructor", "UnitAssembler" } do
		if (require :: any)(`../core/world/blocks/units/{name}`).instanceOf(block) then
			return true
		end
	end
	return false
end

local function unitBuilt(self: Built, unit: any, block: any, player: any)
	self.push({
		type = "unitBuilt",
		tick = self.now(),
		unit = unit.id,
		unitType = unit.type.name,
		block = block.name,
		team = unit.team.name,
		player = if player ~= nil then player.con.uuid else nil,
	})
end

function Built.listen(now: () -> number, push: (event: any) -> ()): Built
	local self: Built = setmetatable({ now = now, push = push, counts = {}, since = 0, had = {} }, Built)
	Events.on(EventType.BlockBuildEndEvent, function(e: any)
		count(self, e)
	end)
	Events.on(EventType.UnitCreateEvent, function(e: any)
		local factory = e.spawner
		-- An enemy's base makes units too, and a sandbox's sources as many as fit.
		if factory ~= nil and makes(factory.block) and e.unit.team:data().players.size > 0 then
			unitBuilt(self, e.unit, factory.block, accessed(factory))
		end
	end)
	-- A better core gives its players another unit. What they come into the world with isn't one that they built.
	Events.on(EventType.UnitChangeEvent, function(e: any)
		local unit, con = e.unit, e.player.con
		if unit == nil or not unit.spawnedByCore or con == nil then
			return
		end
		local had, name = self.had[con.uuid], unit.type.name
		if had == nil then
			self.had[con.uuid] = { [name] = true }
		elseif not had[name] then
			had[name] = true
			local core = e.player:closestCore()
			if core ~= nil then
				unitBuilt(self, unit, core.block, e.player)
			end
		end
	end)
	Events.on(EventType.WorldLoadEvent, function()
		self.had = {}
	end)
	Events.on(EventType.PlayerLeave, function(e: any)
		if e.player.con ~= nil then
			self.had[e.player.con.uuid] = nil
		end
	end)
	return self
end

-- Tells what is counted.
function Built.flush(self: Built)
	local counts = self.counts
	if #counts == 0 then
		return
	end
	self.counts = {}
	for _, one in counts do
		self.push({
			type = "blocksBuilt",
			tick = self.now(),
			player = one.player,
			team = one.team,
			blocks = table.freeze(one.blocks),
		})
	end
end

function Built.update(self: Built)
	if #self.counts > 0 then
		local now = self.now()
		-- Before it, if a new round has begun.
		if now >= self.since + Built.TICKS or now < self.since then
			self:flush()
		end
	end
end

return Built
