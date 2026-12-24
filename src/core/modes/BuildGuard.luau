--!strict
-- Rodustry: original file (GPL-3.0).
-- Who may build and take down what in a game that everyone shares: only a block's builder may deconstruct it, unless the
-- players vote to let anyone, and each player begins only so many builds in a while.
--
-- allow(action) is an Administration.ActionFilter, which upstream's server asks about each thing a player wants to do
-- (NetServer.clientSnapshot). Whatever else takes players' intents asks it too.
--
-- A block's builder is the player who began it. A unit no player controls doesn't become one: a block it rebuilds stays
-- its builder's. Replacing another's block takes it down, and so does picking it up, so both follow the same rule. Two
-- players may still build one block together.
--
-- What a player asked for while a place was free may only begin once someone else has built there: as a site begins, the
-- plans of others that would take it down are dropped. And no unit is told to pick up blocks by itself (loadBlocksCommand),
-- since nobody asks whose they are.
local ActionType = (require("../net/Administration") :: any).ActionType
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local ModeEvents = require("./ModeEvents")
local Team = require("../game/Team")
local TowerConfig = require("./TowerConfig")
local UnitCommand = require("../ai/UnitCommand") :: any

local BuildGuard = {}
BuildGuard.__index = BuildGuard

type Vote = {
	uuid: string,
	build: any,
	x: number,
	y: number,
	-- By each voter's uuid.
	votes: { [string]: boolean },
	ends: number,
}

type Fields = {
	config: TowerConfig.TowerConfig,
	-- The guard's own clock, in ticks.
	now: number,
	-- The uuids of who is here.
	present: { string },
	-- Each block's builder, by its middle tile's position.
	builders: { [number]: string },
	-- The buildings anyone may take down.
	open: { [any]: boolean },
	-- When each player began their latest builds, oldest first.
	placed: { [string]: { number } },
	broken: { [string]: { number } },
	-- Units whose player has just reached a limit.
	over: { any },
	vote: Vote?,
	drop: () -> (),
}

export type BuildGuard = typeof(setmetatable({} :: Fields, BuildGuard))

local function vars(): any
	return (require :: any)("../Vars")
end

local function isSite(build: any): boolean
	local ConstructBlock = (require :: any)("../world/blocks/ConstructBlock")
	return ConstructBlock.instanceOf(build.block)
end

local function isCore(build: any): boolean
	return ((require :: any)("../world/blocks/storage/CoreBlock")).instanceOf(build.block)
end

function BuildGuard.new(config: TowerConfig.TowerConfig): BuildGuard
	local self: BuildGuard
	self = setmetatable(
		{
			config = config,
			now = 0,
			present = {},
			builders = {},
			open = {},
			placed = {},
			broken = {},
			over = {},
			vote = nil,
			drop = Events.collect(function()
				Events.on(EventType.BlockBuildBeginEvent, function(e: any)
					self:began(e)
				end)
			end),
		} :: Fields,
		BuildGuard
	)
	return self
end

function BuildGuard.stop(self: BuildGuard)
	self.drop()
end

-- For a new map: no block has a builder, and no vote is on.
function BuildGuard.reset(self: BuildGuard)
	self.now = 0
	self.builders = {}
	self.open = {}
	self.placed = {}
	self.broken = {}
	self.over = {}
	self.vote = nil
end

function BuildGuard.join(self: BuildGuard, uuid: string)
	if table.find(self.present, uuid) == nil then
		table.insert(self.present, uuid)
	end
end

function BuildGuard.leave(self: BuildGuard, uuid: string)
	local index = table.find(self.present, uuid)
	if index ~= nil then
		table.remove(self.present, index)
	end
	if self.vote ~= nil then
		self.vote.votes[uuid] = nil
		self:count()
	end
end

-- Takes the times that no longer count off a list, and says whether it has room for another.
local function hasRoom(times: { number }, rate: TowerConfig.Rate, now: number): boolean
	while times[1] ~= nil and times[1] <= now - rate.ticks do
		table.remove(times, 1)
	end
	return #times < rate.count
end

local function timesOf(lists: { [string]: { number } }, uuid: string): { number }
	local times = lists[uuid]
	if times == nil then
		times = {}
		lists[uuid] = times
	end
	return times
end

-- Whether a player may build this at a tile, whose buildings that are in its way it takes down.
local function mayPlace(self: BuildGuard, uuid: string, tile: any, block: any): boolean
	local build = tile.build
	if build ~= nil and build.tile == tile and isSite(build) and build.current == block then
		return true -- helping with it, or going on
	end
	local mine = true
	tile:getLinkedTilesAs(block, function(other: any)
		-- A core can only be replaced by a bigger one, which is everyone's gain.
		if other.build ~= nil and not isCore(other.build) and not self:mayBreak(uuid, other.build) then
			mine = false
		end
	end)
	return mine
end

-- Drops what the players but the one of this unit still have in line and may not do any more, now that this site is there.
-- Only a plan that lies on some of it can be one, and there may be thousands in line: those are asked about, and no other.
local function dropPlans(self: BuildGuard, site: any, beginner: any?)
	local size, o = site.block.size, site.block.sizeOffset
	local left, bottom = site.tile.x + o, site.tile.y + o
	local right, top = left + size, bottom + size
	for _, player in ((require :: any)("../gen/Groups")).player do
		local unit = player.unit
		if unit == nil or unit == beginner or unit.plans == nil then
			continue
		end
		local uuid, plans = player:uuid(), unit.plans
		for i = plans.size - 1, 0, -1 do
			local plan = plans:get(i)
			local x, y, wide = plan.x, plan.y, 1
			if not plan.breaking then
				local block = plan.block
				wide = block.size
				x, y = x + block.sizeOffset, y + block.sizeOffset
			end
			if x >= right or y >= top or x + wide <= left or y + wide <= bottom then
				continue
			end
			local tile = plan:tile()
			if tile == nil then
				continue
			end
			local may
			if plan.breaking then
				may = tile.build == nil or self:mayBreak(uuid, tile.build)
			else
				may = mayPlace(self, uuid, tile, plan.block)
			end
			if not may then
				plans:removeIndex(i)
			end
		end
	end
end

function BuildGuard.began(self: BuildGuard, e: any)
	local pos = e.tile:pos()
	local player = if e.unit == nil then nil else e.unit:getPlayer()
	if e.breaking then
		-- The site that is left while it comes down is as open as the block was.
		for _, build in e.tile.build.prevBuild do
			if self.open[build] then
				self.open[build] = nil
				self.open[e.tile.build] = true
			end
		end
	elseif player ~= nil then
		self.builders[pos] = player:uuid()
	end

	if not e.breaking and e.tile.build ~= nil then
		dropPlans(self, e.tile.build, e.unit)
	end

	if player ~= nil then
		local uuid = player:uuid()
		local times = timesOf(if e.breaking then self.broken else self.placed, uuid)
		table.insert(times, self.now)
		if not hasRoom(times, if e.breaking then self.config.breakRate else self.config.placeRate, self.now) then
			table.insert(self.over, e.unit)
		end
	end
end

-- Whether a player may take a building down.
function BuildGuard.mayBreak(self: BuildGuard, uuid: string, build: any): boolean
	return build.team == Team.derelict or self.open[build] == true or self.builders[build.tile:pos()] == uuid
end

function BuildGuard.allow(self: BuildGuard, action: any): boolean
	local tile, uuid = action.tile, action.player:uuid()
	-- A factory's config is what the units it makes are told.
	local lifts = UnitCommand.loadBlocksCommand
	if lifts ~= nil and (action.unitCommand == lifts or action.config == lifts) then
		return false
	elseif tile == nil then
		return true
	end

	if action.type == ActionType.pickupBlock then
		return tile.build == nil or self:mayBreak(uuid, tile.build)
	elseif action.type == ActionType.breakBlock then
		local build = tile.build
		if build == nil then
			return hasRoom(timesOf(self.broken, uuid), self.config.breakRate, self.now)
		end
		-- One that is already coming down was counted when it began.
		return self:mayBreak(uuid, build)
			and (isSite(build) or hasRoom(timesOf(self.broken, uuid), self.config.breakRate, self.now))
	elseif action.type == ActionType.placeBlock then
		local build = tile.build
		if build ~= nil and build.tile == tile and isSite(build) and build.current == action.block then
			return true
		end
		return mayPlace(self, uuid, tile, action.block)
			and hasRoom(timesOf(self.placed, uuid), self.config.placeRate, self.now)
	end
	return true
end

-- Whether a plan that allow refuses is only over the limit, and may begin later. A client keeps such a one in line, so that
-- of a long line of conveyors nothing is lost.
function BuildGuard.waits(self: BuildGuard, uuid: string, tile: any, plan: any): boolean
	local times, rate, may = self.placed, self.config.placeRate, nil
	if plan.breaking then
		times, rate = self.broken, self.config.breakRate
		may = tile.build == nil or self:mayBreak(uuid, tile.build)
	else
		may = mayPlace(self, uuid, tile, plan.block)
	end
	return may and not hasRoom(timesOf(times, uuid), rate, self.now)
end

-- How many votes pass one now: more than half of who is here.
function BuildGuard.needed(self: BuildGuard): number
	return #self.present // 2 + 1
end

-- A player asks to have the block at a tile opened, which is their own vote for it. Returns why it can't be, or nil.
function BuildGuard.callVote(self: BuildGuard, uuid: string, x: number, y: number): string?
	if table.find(self.present, uuid) == nil then
		return "notPlaying"
	elseif self.vote ~= nil then
		return "voteRunning"
	end
	local build = vars().world:build(x, y)
	if build == nil then
		return "noBlock"
	elseif self:mayBreak(uuid, build) then
		return "allowed"
	elseif not build.block:canBreak(build.tile) or build.block.unbreakable then
		return "unbreakable"
	end
	self.vote = {
		uuid = uuid,
		build = build,
		x = build.tile.x,
		y = build.tile.y,
		votes = { [uuid] = true },
		ends = self.now + self.config.voteTicks,
	}
	Events.fire(ModeEvents.BreakVoteStartEvent.new(uuid, build.tile.x, build.tile.y, self:needed()))
	self:count()
	return nil
end

-- A player's vote, or a change of it. Returns whether there was one to vote in.
function BuildGuard.castVote(self: BuildGuard, uuid: string, yes: boolean): boolean
	if self.vote == nil or table.find(self.present, uuid) == nil then
		return false
	end
	self.vote.votes[uuid] = yes
	self:count()
	return true
end

function BuildGuard.endVote(self: BuildGuard, passed: boolean)
	local vote = self.vote :: Vote
	self.vote = nil
	if passed then
		self.open[vote.build] = true
	end
	Events.fire(ModeEvents.BreakVoteEndEvent.new(vote.uuid, vote.x, vote.y, passed))
end

-- Ends the vote if it can't come out another way.
function BuildGuard.count(self: BuildGuard)
	local yes, no = 0, 0
	for _, uuid in self.present do
		local vote = (self.vote :: Vote).votes[uuid]
		if vote == true then
			yes += 1
		elseif vote == false then
			no += 1
		end
	end
	if yes >= self:needed() then
		self:endVote(true)
	elseif #self.present - no < self:needed() then
		self:endVote(false)
	end
end

-- After each update of the game.
function BuildGuard.update(self: BuildGuard, delta: number)
	self.now += delta

	-- What a player at their limit still had in line, all but what has begun.
	for _, unit in self.over do
		local plans = unit.plans
		for i = plans.size - 1, 0, -1 do
			local plan = plans:get(i)
			local tile = plan:tile()
			if tile == nil or tile.build == nil or not isSite(tile.build) then
				plans:removeIndex(i)
			end
		end
	end
	table.clear(self.over)

	local vote = self.vote
	if vote ~= nil then
		if vote.build.tile.build ~= vote.build or self.now >= vote.ends then
			self:endVote(false)
		end
	end
	for build in self.open do
		if build.tile.build ~= build then
			self.open[build] = nil
		end
	end
end

return BuildGuard
