--!strict
-- Rodustry: original file (GPL-3.0).
-- The campaign that a place's server plays (Server.start's option `campaign`, docs/API.md, "A campaign's server"): what its
-- world is made of, whenever that begins, and its saves, in a store and for the next world here.
--
--   local campaign = Campaign.new(options, { clock = os.clock, wait = task.wait, spawn = task.spawn, notKept = ... })
--   campaign:begin(Game.make)     loads it and makes its first world; yields if either does
--   campaign.made                 what createWorld takes to go on with it. The same table for as long as it is this campaign,
--                                 with the newest state.
--   campaign:given(made)          what the place gives nextRound, as the game is to have it
--   campaign:begins(made)         the world before is gone, and this is what the next is made of: a campaign that was given is
--                                 the server's own from here on. Another world only comes between.
--   campaign:back()               it couldn't be made, and the last world begins again: so does its campaign
--   campaign:begun(made)          it is there
--   campaign:hear(event)          each event of its world
--   campaign:take(world)          has the newest state be what this world is now
--   campaign:update(world, later) every few seconds: saves it if it is time. No world: there is none, or it isn't a campaign. later is given what
--                                 reads nothing of the game, to run a bit at a time.
--   campaign:write(world, later)  the same for someone who wants it now: the Writing that they get it from, the one that is under way if it can be
--   campaign:close(world)         the last save, for which it yields, and lets go of it. Whoever calls it again waits too. It
--                                 may come while begin still loads: then no world begins.
--
-- To write a campaign takes as long as to save its sector's map, in one piece, and to deflate it even longer, which update leaves to later. So it is
-- done as a sector begins, is captured or lost, as something is researched, and every two minutes, as upstream's own autosave.
local CampaignStore = require("./CampaignStore")
local Writing = require("./Writing")

local Campaign = {}
Campaign.__index = Campaign

-- The seconds from one save to the next, and the least when something has happened that is worth one.
Campaign.EVERY, Campaign.SOON = 120, 30
-- After how many seconds one that is still being made isn't waited for any more: Roblox may have stopped its thread.
Campaign.LONGEST = 600
-- How often the last save is tried, and the seconds before the next try, twice as many each time. The server has 30
-- seconds to close.
Campaign.TRIES, Campaign.WAIT = 4, 1

local WORTH = { sectorStarted = true, sectorCaptured = true, sectorLost = true, researched = true }

-- What a place says of it.
export type Options = {
	-- Whose it is: they research and launch. Nobody's, if nil. Asked each time a player enters.
	isOwner: ((player: Player) -> boolean)?,
	-- Its planets, "serpulo" and "erekir": both, if nil.
	planets: { string }?,
	-- Where it is between servers: nowhere, if nil.
	store: CampaignStore.Interface?,
	-- For a campaign that the store doesn't have yet: a state to go on with, a new one if nil, and the sector to begin on.
	state: buffer?,
	sector: any,
	seed: number?,
}

local FIELDS: { [string]: { string } } = {
	isOwner = { "function" },
	planets = { "table" },
	store = { "table" },
	state = { "buffer" },
	sector = { "string", "table" },
	seed = { "number" },
}

export type Host = {
	clock: () -> number,
	wait: (seconds: number) -> (),
	spawn: (run: () -> ()) -> (),
	-- Hears that it couldn't be saved, and whether this server won't any more: another one has it.
	notKept: (problem: string, over: boolean) -> (),
}

export type Campaign = typeof(setmetatable(
	{} :: {
		options: Options,
		host: Host,
		made: any,
		-- The one before, for as long as nobody knows whether this one's world can be.
		before: any,
		-- Whether this server has loaded it and may save it.
		held: boolean,
		-- Whether the store has yet to get the newest state, and whether something has happened that is worth a save.
		unsaved: boolean,
		due: boolean,
		-- When the store was last asked for anything.
		asked: number,
		-- When it was last saved, or that was tried, and the world and its tick that the newest state is of.
		saved: number,
		world: any,
		tick: number,
		busy: boolean,
		-- Counts the newest states that came by another way than later's. One that later still makes is dropped if it is older than that.
		taken: number,
		-- What later makes, the last one if there are more, and whether the last one that it was to make failed.
		writing: Writing.Writing?,
		failed: boolean,
		closed: boolean,
		done: boolean,
	},
	Campaign
))

-- Errors if a place's options can't be.
function Campaign.check(options: Options)
	for name, value in options :: any do
		local kinds = FIELDS[name]
		if kinds == nil then
			error(`Rodustry: campaign has no "{tostring(name)}"`, 0)
		elseif table.find(kinds, type(value)) == nil then
			error(`Rodustry: campaign's "{name}" is a {table.concat(kinds, " or a ")}, not a {type(value)}`, 0)
		end
	end
	local store: any = options.store
	if store ~= nil and (type(store.load) ~= "function" or type(store.save) ~= "function") then
		error(`Rodustry: campaign's "store" has the functions load and save`, 0)
	end
end

function Campaign.new(options: Options, host: Host): Campaign
	Campaign.check(options)
	return setmetatable({
		options = options,
		host = host,
		made = {
			campaign = { state = options.state, sector = options.sector },
			planets = options.planets,
			seed = options.seed,
		},
		before = nil :: any,
		held = false,
		unsaved = false,
		due = false,
		asked = host.clock(),
		saved = host.clock(),
		world = nil :: any,
		tick = 0,
		busy = false,
		taken = 0,
		writing = nil :: Writing.Writing?,
		failed = false,
		closed = false,
		done = false,
	}, Campaign)
end

local CLOSED = "Rodustry: the server closed while the campaign was loading"

-- Loads the campaign and makes its first world. Errors if either can't be, or if it was closed in the meantime: then this
-- server has let go of it.
function Campaign.begin(self: Campaign, make: (made: any) -> any): any
	local store = self.options.store
	if store ~= nil then
		-- close waits for the answer: until it is there, nobody knows whether this server holds the campaign.
		self.busy = true
		local ok, state: any = pcall(function(): any
			return store:load()
		end)
		self.held, self.busy = ok, false
		if not ok then
			error(`Rodustry: the campaign can't be loaded: {state}`, 0)
		elseif state ~= nil then
			self.made.campaign = { state = state }
		end
	end
	if self.closed then
		error(CLOSED, 0)
	end
	local ok, world: any = pcall(make, self.made)
	if not ok then
		self:close()
		error(world, 0)
	elseif self.closed then
		world:close()
		error(CLOSED, 0)
	end
	self.saved = self.host.clock()
	return world
end

-- What the place gives for the next round, as its world is made of it: a campaign has a table of its own, whose state is kept
-- the newest, and the place's stays as it is.
function Campaign.given(_self: Campaign, made: any): any
	if type(made) ~= "table" or type(made.campaign) ~= "table" then
		return made
	end
	local own = table.clone(made)
	own.campaign = table.clone(made.campaign)
	return own
end

-- Has this be the server's campaign. What it is made of is all that there is of it, until its world is saved.
local function become(self: Campaign, made: any)
	self.made, self.unsaved = made, made.campaign.state ~= nil
	self.taken += 1
end

function Campaign.begins(self: Campaign, made: any)
	if type(made) ~= "table" or type(made.campaign) ~= "table" or made == self.made then
		return
	end
	-- One whose world never came to be is none to go back to.
	self.before = self.before or self.made
	become(self, made)
end

function Campaign.back(self: Campaign)
	if self.before ~= nil then
		become(self, self.before)
		self.before = nil
	end
end

function Campaign.begun(self: Campaign, made: any)
	-- What later had to do with the world before is dropped.
	self.writing = nil
	if made == self.made then
		self.before = nil
	end
end

function Campaign.hear(self: Campaign, event: any)
	self.due = self.due or WORTH[event.type] == true
end

-- Whether this world has gone on since the newest state.
local function moved(self: Campaign, world: any): boolean
	return self.world ~= world or self.tick ~= world:status().tick
end

local function take(self: Campaign, world: any)
	self.taken += 1
	local ok, state: any = pcall(function(): any
		return world:saveCampaign()
	end)
	if ok then
		self.made.campaign = { state = state }
		self.world, self.tick, self.unsaved = world, world:status().tick, true
	else
		self.host.notKept(tostring(state), false)
	end
end

function Campaign.take(self: Campaign, world: any)
	if not self.closed and (self.due or moved(self, world)) then
		take(self, world)
	end
end

-- Has the store save the newest state, or hold it, if it has that. Yields. Returns whether there is nothing left to try.
local function save(self: Campaign, leaving: boolean): boolean
	local store = self.options.store :: CampaignStore.Interface
	local state = if self.unsaved then self.made.campaign.state else nil
	self.busy, self.unsaved, self.asked = true, false, self.host.clock()
	local ok, ours: any = pcall(function(): any
		return store:save(state, leaving)
	end)
	self.busy = false
	if not ok then
		self.unsaved = self.unsaved or state ~= nil
		self.host.notKept(tostring(ours), false)
	elseif not ours then
		self.held = false
		self.host.notKept("another server has this campaign", true)
	end
	return ok
end

-- Has the store get the newest state, or hold the campaign, unless it is at that.
local function keep(self: Campaign)
	if self.held and not self.busy then
		self.host.spawn(function()
			save(self, false)
		end)
	end
end

-- take(), but later has it, some ms after each tick: first the writing of the world, which goes on meanwhile, and then the rest. What `keeps` is for the
-- store once it is there. If it fails, the next one is written all in one tick, as this one might fail the same way each time.
local function takeLater(self: Campaign, world: any, later: (run: () -> ()) -> ()): Writing.Writing
	local writing = Writing.new(world, self.host.clock())
	self.writing = writing
	later(function()
		if self.closed and writing.waiting == 0 then
			writing:drop()
			return
		end
		local tick, taken = 0, 0
		writing:run(function(): () -> buffer
			return world:captureCampaign(not self.failed)
		end, function()
			tick, taken = world:status().tick, self.taken
			if self.options.store == nil then
				-- It is as good as one of its own.
				self.saved, self.due = self.host.clock(), false
			end
		end)
		if self.writing == writing then
			self.writing = nil
		end
		self.failed = writing.problem ~= nil
		if self.closed then
			return
		elseif writing.problem == nil and self.taken == taken then
			self.made.campaign = { state = writing.state }
			self.world, self.tick, self.unsaved = world, tick, true
		end
		if writing.keeps then
			if writing.problem ~= nil then
				-- What was worth it still is.
				self.due = self.due or writing.due
				self.host.notKept(writing.problem, false)
			end
			keep(self)
		end
	end)
	return writing
end

function Campaign.write(self: Campaign, world: any, later: (run: () -> ()) -> ()): Writing.Writing
	local writing = self.writing
	return if writing ~= nil and writing:isOpen(world) then writing else takeLater(self, world, later)
end

function Campaign.update(self: Campaign, world: any?, later: ((run: () -> ()) -> ())?)
	local now = self.host.clock()
	if self.closed or self.busy or now - self.saved < (if self.due then Campaign.SOON else Campaign.EVERY) then
		return
	end
	local writing = self.writing
	if writing ~= nil and not writing:isOver() and now - writing.began < Campaign.LONGEST then
		if writing.keeps then
			-- One after the other, or a slow server might never be through with any. The campaign is held meanwhile.
			if now - self.asked >= Campaign.EVERY then
				keep(self)
			end
		else
			-- The place asked for it, and it is as good as one of its own.
			writing.keeps, writing.due, self.saved = true, self.due, now
			self.due = self.due and writing.taken
		end
		return
	end
	self.saved = now
	local takes = world ~= nil and (self.due or moved(self, world))
	if takes and later ~= nil then
		local own = takeLater(self, world, later)
		own.keeps, own.due, self.due = true, self.due, false
		return
	end
	if world ~= nil then
		self.due = false
	end
	if takes then
		take(self, world)
	end
	keep(self)
end

function Campaign.close(self: Campaign, world: any?)
	if self.closed then
		while not self.done do
			self.host.wait(0.1)
		end
		return
	end
	if world ~= nil then
		self:take(world)
	end
	self.closed = true
	while self.busy do
		self.host.wait(0.1)
	end
	local seconds = Campaign.WAIT
	for try = 1, Campaign.TRIES do
		if not self.held or save(self, true) then
			break
		elseif try < Campaign.TRIES then
			self.host.wait(seconds)
			seconds *= 2
		end
	end
	self.done = true
end

return Campaign
