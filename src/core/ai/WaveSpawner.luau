--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/WaveSpawner.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but the damage of a ground spawn's shockwave (Damage).

-- Where waves come from: the map's spawn tiles and, in attack maps, the wave team's cores. Spawns each wave's units.
--
-- The translation:
-- - The overloads that differ in arity are one method each: eachGroundSpawn(cons), with cons(tileX, tileY), and
--   upstream's private eachGroundSpawn(filterPos, cons), with cons(x, y, shockwave) in world units. spawnEffect(unit)
--   is the server's side, and spawnEffect(x, y, rotation, type) the static one a client runs.
-- - spawnEffect(unit) calls the static one itself, where upstream's Call.spawnEffect does on a server without clients.
--
-- Partial (port/status.json), erroring "not yet ported": doShockwave, once its effect shows, for Damage.damage.
local Angles = require("../arc/math/Angles")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Fx = require("../content/Fx")
local Geometry = require("../arc/math/geom/Geometry")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Seq = require("../arc/struct/Seq")
local StatusEffects = require("../content/StatusEffects")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")
local World = require("../core/World")

local f32 = Num.f32

local tilesize = Vars.tilesize
local margin = 0
local coreMargin = tilesize * 2
local maxSteps = 30

local WaveSpawner = {}
WaveSpawner.__index = WaveSpawner

type Fields = {
	tmpCount: number,
	spawns: Seq.Seq,
	spawning: boolean,
	any: boolean,
	firstSpawn: any?,
}

export type WaveSpawner = typeof(setmetatable({} :: Fields, WaveSpawner))

function WaveSpawner.new(): WaveSpawner
	local self = setmetatable(
		{
			tmpCount = 0,
			spawns = Seq.new(false),
			spawning = false,
			any = false,
			firstSpawn = nil,
		} :: Fields,
		WaveSpawner
	)

	Events.on(EventType.WorldLoadEvent, function()
		self:reset()
	end)

	Events.on(EventType.TileOverlayChangeEvent, function(e: any)
		local spawnBlock = Vars.content:block("spawn")
		if e.previous == spawnBlock then
			self.spawns:remove(e.tile)
		end
		if e.overlay == spawnBlock then
			self.spawns:add(e.tile)
		end
	end)

	return self
end

function WaveSpawner.getFirstSpawn(self: WaveSpawner): any?
	self.firstSpawn = nil
	self:eachGroundSpawn(function(cx: number, cy: number)
		self.firstSpawn = Vars.world:tile(cx, cy)
	end)
	return self.firstSpawn
end

function WaveSpawner.countSpawns(self: WaveSpawner): number
	return self.spawns.size
end

function WaveSpawner.getSpawns(self: WaveSpawner): Seq.Seq
	return self.spawns
end

-- Returns true if the player is near a ground spawn point.
function WaveSpawner.playerNear(self: WaveSpawner): boolean
	local state, player = Vars.state, (Vars :: any).player
	return state:hasSpawns()
		and not player:dead()
		and self.spawns:containsBoolf(function(g: any): boolean
			return Mathf.dst(g.x * tilesize, g.y * tilesize, player.x, player.y) < state.rules.dropZoneRadius
				and player.team ~= state.rules.waveTeam
		end)
end

function WaveSpawner.spawnEnemies(self: WaveSpawner)
	local state = Vars.state
	self.spawning = true

	self:eachGroundSpawn(-1, function(spawnX: number, spawnY: number, doShockwave: boolean)
		if doShockwave then
			self:doShockwave(spawnX, spawnY)
		end
	end)

	for _, group in state.rules.spawns do
		if group.type == nil then
			continue
		end

		local spawned = group:getSpawned(state.wave - 1)
		if spawned == 0 then
			continue
		end

		if state:isCampaign() then
			local multiplier = state:getPlanet().campaignRules.difficulty.enemySpawnMultiplier
			-- when spawning a boss, round down, so 1.5x (hard) * 1 boss does not result in 2 bosses
			spawned = math.max(
				1,
				if group.effect == StatusEffects.boss
					then Num.toInt(f32(spawned * multiplier))
					else Mathf.round(f32(spawned * multiplier))
			)
		end

		if group.type.flying then
			local spread = f32(margin / 1.5)

			self:eachFlyerSpawn(group.spawn, function(spawnX: number, spawnY: number)
				for _ = 1, spawned do
					local x = f32(spawnX + Mathf.range(spread))
					self:spawnUnit(group, x, f32(spawnY + Mathf.range(spread)))
				end
			end)
		else
			local spread = tilesize * 2

			self:eachGroundSpawn(group.spawn, function(spawnX: number, spawnY: number, _doShockwave: boolean)
				for _ = 1, spawned do
					Tmp.v1:rnd(spread)

					self:spawnUnit(group, f32(spawnX + Tmp.v1.x), f32(spawnY + Tmp.v1.y))
				end
			end)
		end
	end

	Time.run(121, function()
		self.spawning = false
	end)
end

function WaveSpawner.spawnUnit(self: WaveSpawner, group: any, x: number, y: number)
	local state, world = Vars.state, Vars.world
	group:createUnitAt(
		if group.team == nil then state.rules.waveTeam else group.team,
		x,
		y,
		Angles.angle(x, y, world:width() / 2 * tilesize, world:height() / 2 * tilesize),
		state.wave - 1,
		function(unit: any)
			self:spawnEffect(unit)
		end
	)
end

function WaveSpawner.doShockwave(_self: WaveSpawner, x: number, y: number)
	Fx.spawnShockwave:at(x, y, Vars.state.rules.dropZoneRadius)
	error("WaveSpawner: not yet ported (Damage.damage)", 2)
end

-- eachGroundSpawn(cons): calls cons(tileX, tileY) for each place ground units come from. eachGroundSpawn(filterPos,
-- cons): calls cons(x, y, shockwave), in world units, for the one at the packed position filterPos, or for all if it
-- is -1.
function WaveSpawner.eachGroundSpawn(self: WaveSpawner, a: any, b: ((number, number, boolean) -> ())?)
	if b == nil then
		local each: (number, number) -> () = a
		self:eachGroundSpawn(-1, function(x: number, y: number, _shock: boolean)
			each(World.toTile(x), World.toTile(y))
		end)
		return
	end
	local filterPos: number, cons = a, b
	local state, world = Vars.state, Vars.world
	if state:hasSpawns() then
		for _, tile in self.spawns do
			if filterPos ~= -1 and filterPos ~= tile:pos() then
				continue
			end

			cons(tile:worldx(), tile:worldy(), true)
		end
	end

	if
		state.rules.wavesSpawnAtCores
		and state.rules.attackMode
		and state.teams:isActive(state.rules.waveTeam)
		and not state.teams:playerCores():isEmpty()
	then
		local firstCore = state.teams:playerCores():first()
		for _, core in state.rules.waveTeam:cores() do
			if filterPos ~= -1 and filterPos ~= core:pos() then
				continue
			end

			if core.commandPos ~= nil then
				cons(core.commandPos.x, core.commandPos.y, false)
			else
				local valid = false

				local v1 = Tmp.v1
				v1:set(firstCore)
					:sub(core)
					:limit(f32(coreMargin + f32(f32(core.block.size * tilesize / 2) * Mathf.sqrt2)))

				-- keep moving forward until the max step amount is reached
				for _ = 1, maxSteps do
					local tx, ty = World.toTile(f32(core.x + v1.x)), World.toTile(f32(core.y + v1.y))
					self.any = false
					Geometry.circle(tx, ty, world:width(), world:height(), 3, function(x: number, y: number)
						if world:solid(x, y) then
							self.any = true
						end
					end)

					-- nothing is in the way, spawn it
					if not self.any then
						valid = true
						break
					else
						-- make the vector longer
						v1:setLength(f32(v1:len() + f32(tilesize * f32(1.1))))
					end
				end

				if valid then
					cons(f32(core.x + v1.x), f32(core.y + v1.y), false)
				end
			end
		end
	end
end

function WaveSpawner.eachFlyerSpawn(self: WaveSpawner, filterPos: number, cons: (number, number) -> ())
	local state, world = Vars.state, Vars.world
	local width, height = world:width(), world:height()
	for _, tile in self.spawns do
		if filterPos ~= -1 and filterPos ~= tile:pos() then
			continue
		end

		if not state.rules.airUseSpawns then
			local angle = Angles.angle(width / 2, height / 2, tile.x, tile.y)
			local trns = f32(f32(math.max(width, height) * Mathf.sqrt2) * tilesize)
			local spawnX =
				Mathf.clamp(f32(width * tilesize / 2 + Angles.trnsx(angle, trns)), -margin, width * tilesize + margin)
			local spawnY =
				Mathf.clamp(f32(height * tilesize / 2 + Angles.trnsy(angle, trns)), -margin, height * tilesize + margin)
			cons(spawnX, spawnY)
		else
			cons(tile:worldx(), tile:worldy())
		end
	end

	if state.rules.wavesSpawnAtCores and state.rules.attackMode and state.teams:isActive(state.rules.waveTeam) then
		for _, core in state.rules.waveTeam:data().cores do
			if filterPos ~= -1 and filterPos ~= core:pos() then
				continue
			end

			cons(core.x, core.y)
		end
	end
end

function WaveSpawner.countGroundSpawns(self: WaveSpawner): number
	self.tmpCount = 0
	self:eachGroundSpawn(function()
		self.tmpCount += 1
	end)
	return self.tmpCount
end

function WaveSpawner.countFlyerSpawns(self: WaveSpawner): number
	self.tmpCount = 0
	self:eachFlyerSpawn(-1, function()
		self.tmpCount += 1
	end)
	return self.tmpCount
end

function WaveSpawner.isSpawning(self: WaveSpawner): boolean
	return self.spawning and not (Vars.net ~= nil and Vars.net:client())
end

function WaveSpawner.reset(self: WaveSpawner)
	self.spawning = false
	self.spawns:clear()

	local spawnBlock = Vars.content:block("spawn")
	for _, tile in Vars.world.tiles do
		if tile:overlay() == spawnBlock then
			self.spawns:add(tile)
		end
	end
end

-- spawnEffect(unit): applies the standard wave spawn effects to a unit - invincibility, unmoving.
-- spawnEffect(x, y, rotation, type): shows them.
function WaveSpawner.spawnEffect(self: WaveSpawner, a: any, y: number?, rotation: number?, u: any?)
	if y == nil then
		local unit = a
		unit:apply(StatusEffects.unmoving, 30)
		unit:apply(StatusEffects.invincible, 60)
		unit:unloaded()

		Events.fire(EventType.UnitSpawnEvent.new(unit))
		self:spawnEffect(unit.x, unit.y, unit.rotation, unit.type)
		return
	end

	local x: number = a
	Fx.unitSpawn:at(x, y, rotation, u)

	Time.run(30, function()
		Fx.spawn:at(x, y)
	end)
end

return WaveSpawner
