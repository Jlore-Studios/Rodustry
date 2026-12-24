--!strict
-- Rodustry: original file (GPL-3.0).
-- The hands of a player of tools/rounds. What they do goes through World.apply, as a client's does: they fly, build what is in
-- their queue, carry items, mine, shoot and send units. What to do is Hex's and Tower's to say. They read the world itself,
-- where a client reads its copy.
local Api = require("../../src/api")
local Groups: any = require("../../src/core/gen/Groups")
local Rand = require("../../src/core/arc/math/Rand")
local Vars: any = require("../../src/core/Vars")

local Player = {}
Player.__index = Player

export type Plan = {
	x: number,
	y: number,
	block: string?,
	rotation: number?,
	config: any?,
	breaking: boolean?,
}

-- Something to bring to a building, from the core.
export type Errand = { x: number, y: number, item: string, amount: number }

type Queued = { plan: Plan, since: number? }

export type Player = typeof(setmetatable(
	{} :: {
		world: Api.World,
		id: string,
		rand: Rand.Rand,
		queue: { Queued },
		errands: { Errand },
		-- What is in hand is on its way to this one.
		carrying: Errand?,
		-- Where to be, in world units, when nothing else says so.
		goalX: number?,
		goalY: number?,
		-- What to shoot at.
		target: any?,
		mining: any?,
		-- What the server refused, by its reason, and what couldn't be built.
		refused: { [string]: number },
		given: number,
		-- When something was last given: the server takes two gifts a second.
		gave: number,
		-- Since when errands have waited for the plans to be done.
		waits: number?,
	},
	Player
))

-- Ticks between a player's snapshots, and how many plans one names: Intents takes 20.
Player.EVERY = 8
local PLANS = 10
-- From how near to build, in world units: BuilderComp's range is 220.
local NEAR = 180
-- From how near things are given and taken: Vars.itemTransferRange is 220.
local REACH = 190
-- How long to wait for one plan before giving it up, in ticks.
local PATIENCE = 40 * 60
-- How long errands wait for plans, in ticks. After that the player goes, and builds on when they are run.
local WAITS = 15 * 60

function Player.new(world: Api.World, id: string, seed: number): Player
	return setmetatable({
		world = world,
		id = id,
		rand = Rand.new(seed),
		queue = {},
		errands = {},
		carrying = nil,
		goalX = nil,
		goalY = nil,
		target = nil,
		mining = nil,
		refused = {},
		given = 0,
		gave = 0,
		waits = nil,
	}, Player) :: any
end

-- What the last round's plans were for is gone.
function Player.reset(self: Player)
	table.clear(self.queue)
	table.clear(self.errands)
	self.carrying, self.goalX, self.goalY, self.target, self.mining = nil, nil, nil, nil, nil
	self.waits = nil
end

-- The player's entity, or nil while they aren't here.
function Player.body(self: Player): any?
	for _, player in Groups.player do
		if player:uuid() == self.id then
			return player
		end
	end
	return nil
end

function Player.ask(self: Player, intent: any): boolean
	local ok, why = self.world:apply(self.id, intent)
	if not ok then
		local reason = `{intent.type}: {why}`
		self.refused[reason] = (self.refused[reason] or 0) + 1
	end
	return ok
end

function Player.build(self: Player, plans: { Plan })
	for _, plan in plans do
		table.insert(self.queue, { plan = plan })
	end
end

function Player.busy(self: Player): boolean
	return #self.queue > 0
end

local function finished(plan: Plan): boolean
	local tile = Vars.world:tile(plan.x, plan.y)
	if tile == nil then
		return true
	elseif plan.breaking then
		return tile.build == nil
	end
	return tile:block().name == plan.block and (not tile:block().rotate or tile.build.rotation == (plan.rotation or 0))
end

-- The plans to send now: the first of the queue that aren't done.
local function plansNow(self: Player, now: number): { Plan }
	local out: { Plan } = {}
	local i = 1
	while i <= #self.queue and #out < PLANS do
		local entry = self.queue[i]
		if finished(entry.plan) then
			table.remove(self.queue, i)
		elseif i == 1 and entry.since ~= nil and now - entry.since > PATIENCE then
			table.remove(self.queue, 1)
			self.given += 1
		else
			if i == 1 and entry.since == nil then
				entry.since = now
			end
			table.insert(out, entry.plan)
			i += 1
		end
	end
	return out
end

local function buildAt(at: { x: number, y: number }): any?
	local tile = Vars.world:tile(at.x, at.y)
	return if tile == nil then nil else tile.build
end

-- One step of carrying: take from the core, or give.
local function carry(self: Player, body: any, now: number)
	local unit, core = body.unit, body.team:core()
	if core == nil then
		return
	end
	local errand = self.carrying or self.errands[1]
	if errand == nil then
		return
	end
	local toX = if self.carrying ~= nil then errand.x * 8 else core.x
	local toY = if self.carrying ~= nil then errand.y * 8 else core.y
	if math.sqrt((unit.x - toX) ^ 2 + (unit.y - toY) ^ 2) > REACH + 15 then
		return
	end
	local home = { x = core.tile.x, y = core.tile.y }
	if self.carrying == nil then
		if unit.stack.amount > 0 then
			if now - self.gave < 31 and now >= self.gave then
				return
			end
			self.gave = now
			self:ask({ type = "transferInventory", build = home })
			return
		end
		table.remove(self.errands, 1)
		local item = Vars.content:item(errand.item)
		if buildAt(errand) == nil or core.items:get(item) < 1 then
			return
		end
		if self:ask({ type = "requestItem", build = home, item = errand.item, amount = errand.amount }) then
			self.carrying = errand
		end
		return
	end
	if now - self.gave < 31 and now >= self.gave then
		return
	end
	self.gave = now
	self.carrying = nil
	local build = buildAt(errand)
	if unit.stack.amount == 0 or build == nil or build.team ~= body.team then
		return
	elseif build:acceptStack(unit:item(), unit.stack.amount, unit) > 0 then
		self:ask({ type = "transferInventory", build = { x = errand.x, y = errand.y } })
	end
end

local function step(from: number, to: number, most: number, dst: number): number
	return if dst <= most then to else from + (to - from) * most / dst
end

-- What the player's client sends now. Call it every Player.EVERY ticks.
function Player.act(self: Player, now: number)
	local body = self:body()
	if body == nil or body:dead() then
		self.carrying = nil
		return
	end
	local unit = body.unit
	local plans = plansNow(self, now)
	local carries = self.carrying ~= nil or #self.errands > 0
	self.waits = if carries then self.waits or now else nil
	local late = self.waits ~= nil and now - self.waits > WAITS

	-- Near what is to be built or shot, else where they mean to be.
	local toX, toY, near = self.goalX or unit.x, self.goalY or unit.y, 8
	local target = self.target
	if target ~= nil and (target.dead or not target:isAdded()) then
		target, self.target = nil, nil
	end
	local core = body.team:core()
	if carries and core ~= nil and (self.carrying ~= nil or #plans == 0 or late) then
		-- To the core for it, and on from there.
		local to = self.carrying
		toX, toY, near = if to ~= nil then to.x * 8 else core.x, if to ~= nil then to.y * 8 else core.y, REACH
	elseif #plans > 0 then
		toX, toY, near = plans[1].x * 8, plans[1].y * 8, NEAR
	elseif target ~= nil then
		toX, toY, near = target.x, target.y, 100
	end
	local dx, dy = toX - unit.x, toY - unit.y
	local dst = math.sqrt(dx * dx + dy * dy)
	local x, y = unit.x, unit.y
	if dst > near then
		local most = math.min(unit:speed() * Player.EVERY, dst - near + 1)
		x, y = step(x, toX, most, dst), step(y, toY, most, dst)
	end
	local aimX, aimY = toX, toY
	if target ~= nil then
		aimX, aimY = target.x, target.y
	end
	local mining = if self.mining ~= nil
			and not carries
			and #plans == 0
		then { x = self.mining.x, y = self.mining.y }
		else nil
	self:ask({
		type = "clientSnapshot",
		x = x,
		y = y,
		pointerX = aimX,
		pointerY = aimY,
		rotation = math.deg(math.atan2(aimY - y, aimX - x)) % 360,
		shooting = target ~= nil and #plans == 0,
		mining = mining,
		plans = plans,
		viewX = x,
		viewY = y,
		viewWidth = 700,
		viewHeight = 400,
	})
	if carries then
		carry(self, body, now)
	end
end

return Player
